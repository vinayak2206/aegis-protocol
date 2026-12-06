// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {AegisAccess, Roles, IPremiumCalculator} from "./interfaces/IAegis.sol";

/// @title PremiumCalculator
/// @notice Transparent, bounded pricing:
///   risk = ceil(coverage * p * m * d)         p: event probability, m: loading multiplier, d: exposure-window factor
///   fee  = ceil(risk * feeBps / 10_000)
///   total = risk + fee
/// @dev ILLUSTRATIVE model, not actuarially validated. All rounding is UP (in the pool's favour).
///      Units: p in bps (10_000 = 100%), m in bps (10_000 = 1.0x), d in bps.
contract PremiumCalculator is AegisAccess, IPremiumCalculator {
    struct RiskParams {
        uint16 probBps;           // [MIN_PROB_BPS, MAX_PROB_BPS]
        uint16 multiplierBps;     // [10_000, 50_000]  (>= 1.0x so price >= modelled expected loss)
        uint16 feeBps;            // [0, 2_000] of risk premium
        uint16 durationBpsPerDay; // [0, 500]  extra loading per day of exposure window
        uint256 minCoverage;
        uint256 maxCoverage;      // 0 => product unknown
    }

    uint16 public constant MIN_PROB_BPS = 10;      // 0.1%
    uint16 public constant MAX_PROB_BPS = 5_000;   // 50%
    uint16 public constant MIN_MULT_BPS = 10_000;  // 1.0x
    uint16 public constant MAX_MULT_BPS = 50_000;  // 5.0x
    uint16 public constant MAX_FEE_BPS = 2_000;    // 20%
    uint16 public constant MAX_DURATION_BPS_PER_DAY = 500;
    uint256 public constant MAX_DURATION_FACTOR_BPS = 30_000;

    mapping(uint32 => RiskParams) public params;

    event ParamsUpdated(uint32 indexed productId, RiskParams params);

    error UnknownProduct();
    error InvalidCoverage();
    error InvalidParams();
    error ZeroPremium();
    error PremiumExceedsCoverage();

    constructor(address treasury_) AegisAccess(treasury_) {}

    function setParams(uint32 productId, RiskParams calldata r) external onlyAegisRole(Roles.PARAM_ADMIN) {
        if (
            r.probBps < MIN_PROB_BPS || r.probBps > MAX_PROB_BPS || r.multiplierBps < MIN_MULT_BPS
                || r.multiplierBps > MAX_MULT_BPS || r.feeBps > MAX_FEE_BPS
                || r.durationBpsPerDay > MAX_DURATION_BPS_PER_DAY || r.maxCoverage == 0 || r.minCoverage == 0
                || r.minCoverage > r.maxCoverage
        ) revert InvalidParams();
        params[productId] = r;
        emit ParamsUpdated(productId, r);
    }

    function quote(uint32 productId, uint256 coverage, uint256 windowSecs)
        public
        view
        returns (uint256 riskPremium, uint256 protocolFee, uint256 total)
    {
        RiskParams memory r = params[productId];
        if (r.maxCoverage == 0) revert UnknownProduct();
        if (coverage < r.minCoverage || coverage > r.maxCoverage) revert InvalidCoverage();

        uint256 d = 10_000 + (windowSecs * r.durationBpsPerDay) / 1 days;
        if (d > MAX_DURATION_FACTOR_BPS) d = MAX_DURATION_FACTOR_BPS;

        riskPremium = Math.ceilDiv(coverage * r.probBps * r.multiplierBps * d, 1e12);
        if (riskPremium == 0) revert ZeroPremium();
        protocolFee = Math.ceilDiv(riskPremium * r.feeBps, 10_000);
        total = riskPremium + protocolFee;
        if (total >= coverage) revert PremiumExceedsCoverage();
    }
}
