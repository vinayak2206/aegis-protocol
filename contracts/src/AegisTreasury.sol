// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Roles} from "./interfaces/IAegis.sol";

/// @title AegisTreasury
/// @notice (1) Holds protocol fees, (2) is the role registry for the whole protocol,
///         (3) owns the global emergency pause.
/// @dev Guardian can pause but NOT unpause. Unpause needs DEFAULT_ADMIN_ROLE (a TimelockController in production),
///      so a compromised guardian can cause delay but cannot silently re-enable a compromised system.
contract AegisTreasury is AccessControl, Pausable {
    using SafeERC20 for IERC20;

    IERC20 public immutable asset;
    uint256 public totalFeesRecorded;
    uint256 public totalFeesWithdrawn;

    event FeeRecorded(uint256 amount, uint256 totalFeesRecorded);
    event FeesWithdrawn(address indexed to, uint256 amount);
    event ProtocolPaused(address indexed by);
    event ProtocolUnpaused(address indexed by);

    error InvalidAmount();

    constructor(IERC20 asset_, address admin) {
        asset = asset_;
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
    }

    /// @notice Accounting hook called by PolicyManager after it transfers the fee here.
    function recordFee(uint256 amount) external onlyRole(Roles.POLICY_MANAGER) {
        totalFeesRecorded += amount;
        emit FeeRecorded(amount, totalFeesRecorded);
    }

    function withdrawFees(address to, uint256 amount) external onlyRole(Roles.TREASURER) {
        if (amount == 0 || to == address(0)) revert InvalidAmount();
        totalFeesWithdrawn += amount;
        asset.safeTransfer(to, amount);
        emit FeesWithdrawn(to, amount);
    }

    function balance() external view returns (uint256) {
        return asset.balanceOf(address(this));
    }

    function pause() external onlyRole(Roles.GUARDIAN) {
        _pause();
        emit ProtocolPaused(msg.sender);
    }

    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
        emit ProtocolUnpaused(msg.sender);
    }
}
