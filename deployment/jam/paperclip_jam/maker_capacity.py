"""Preview one wallet's maker liquidity without creating or advertising an offer."""
from decimal import Decimal, ROUND_CEILING, ROUND_FLOOR
from typing import Annotated, Literal

from jmcore.constants import DUST_THRESHOLD, MAX_MONEY
from jmcore.models import MAX_RELATIVE_FEE_EXPONENT, Offer, OfferType
from jmcore.settings import get_settings
from maker.config import validate_relative_cj_fee
from maker.offer_math import max_fillable_cj_amount
from maker.offers import OfferManager, _quantize_relative_cjfee
from pydantic import BaseModel, ConfigDict, Field, model_validator


Unsigned = Annotated[str, Field(pattern=r'^(0|[1-9][0-9]{0,15})$')]


class MakerTerms(BaseModel):
    """Paperclip sends these same explicit, single-offer overrides to maker/start."""
    model_config = ConfigDict(extra='forbid', strict=True)
    minsize: Unsigned
    txfee: Literal['0']
    ordertype: Literal['sw0reloffer', 'sw0absoffer']
    cjfee_a: Unsigned
    cjfee_r: Annotated[str, Field(pattern=r'^(0|0\.[0-9]{1,12})$')]

    @model_validator(mode='after')
    def validate_terms(self):
        minimum = int(self.minsize)
        if not DUST_THRESHOLD <= minimum <= MAX_MONEY:
            raise ValueError('Choose a supported maker minimum')
        if self.ordertype == 'sw0reloffer':
            if self.cjfee_a != '0':
                raise ValueError('Choose one maker fee')
            validate_relative_cj_fee(self.cjfee_r)
        elif self.cjfee_r != '0' or int(self.cjfee_a) >= minimum:
            raise ValueError('Choose a fixed maker fee below the minimum')
        return self


def fee_bounds(terms, factor):
    """Endpoints of the pinned engine's fee randomization and wire quantization."""
    if terms.ordertype == 'sw0absoffer':
        fee = int(terms.cjfee_a)
        return str(max(0, int(fee * (1 - factor)))), str(int(fee * (1 + factor)))
    validate_relative_cj_fee(terms.cjfee_r, factor)
    fee = Decimal(terms.cjfee_r)
    spread = fee * Decimal(str(factor))
    smallest = Decimal(1).scaleb(-MAX_RELATIVE_FEE_EXPONENT)
    lower = max(smallest, _quantize_relative_cjfee(fee - spread, ROUND_CEILING))
    upper = _quantize_relative_cjfee(fee + spread, ROUND_FLOOR)
    if lower > upper:
        lower = upper = _quantize_relative_cjfee(fee)
    return format(lower, 'f'), format(upper, 'f')


async def maker_capacity(current, terms):
    settings = get_settings().maker
    lower_fee, upper_fee = fee_bounds(terms, settings.cjfee_factor)
    await current.wallet.sync_with_registered_bonds()
    current.authorize()
    # This engine method only needs wallet eligibility settings. It selects a
    # single mixdepth and honors input locks, confirmations, and md0 lineage.
    manager = OfferManager(current.wallet, settings, 'capacity-preview')
    balance = await manager.get_max_offer_balance()
    current.authorize()
    if not 0 <= balance <= MAX_MONEY:
        raise ValueError('Invalid maker balance')
    offer = Offer(counterparty=manager.maker_nick, oid=0, ordertype=OfferType(terms.ordertype),
                  cjfee=lower_fee, txfee=0, minsize=0, maxsize=0, fidelity_bond_value=0)
    ceiling = floor = 0
    if balance:
        low_capacity = max_fillable_cj_amount(offer, balance) or 0
        floor = max(0, int(low_capacity * (1 - settings.size_factor)))
        ceiling = max_fillable_cj_amount(offer.model_copy(update={'cjfee': upper_fee}), balance) or 0
    minimum = int(terms.minsize)
    status = 'insufficient' if ceiling <= minimum else 'variable' if floor <= minimum else 'ready'
    return {'wallet': current.walletname, 'minimum_sat': minimum,
            'eligible_balance_sat': balance, 'max_fillable_sat': ceiling,
            'guaranteed_max_sat': floor, 'change_reserve_sat': DUST_THRESHOLD + 1,
            'status': status}
