import { parseAbi } from "viem";

// Hand-written minimal ABIs. scripts/export-abis.sh exports the compiled ABIs for diffing.
export const usdcAbi = parseAbi([
  "function balanceOf(address) view returns (uint256)",
  "function allowance(address,address) view returns (uint256)",
  "function approve(address,uint256) returns (bool)",
  "function mint(address,uint256)",
]);

export const poolAbi = parseAbi([
  "function totalAssets() view returns (uint256)",
  "function reservedLiabilities() view returns (uint256)",
  "function unearnedPremium() view returns (uint256)",
  "function pendingPayouts() view returns (uint256)",
  "function freeCapital() view returns (uint256)",
  "function utilizationBps() view returns (uint256)",
  "function isSolvent() view returns (bool)",
  "function totalEarnedPremium() view returns (uint256)",
  "function totalClaimsPaid() view returns (uint256)",
  "function totalRefundsPaid() view returns (uint256)",
  "function balanceOf(address) view returns (uint256)",
  "function convertToAssets(uint256) view returns (uint256)",
  "function maxWithdraw(address) view returns (uint256)",
  "function lockedUntil(address) view returns (uint64)",
  "function deposit(uint256,address) returns (uint256)",
  "function withdraw(uint256,address,address) returns (uint256)",
]);

const policyTuple =
  "(address holder,uint32 productId,bytes32 eventId,uint256 coverage,uint256 netPremium,uint256 fee,uint64 purchasedAt,uint64 expiresAt,uint8 status)";
export const pmAbi = parseAbi([
  "function policyCount() view returns (uint256)",
  "function policiesOf(address) view returns (uint256[])",
  `function getPolicy(uint256) view returns (${policyTuple})`,
  "function buyPolicy(uint32,bytes32,uint256,uint256) returns (uint256)",
]);

const eventTuple =
  "(uint8 status,uint64 startTime,uint64 reportDeadline,uint64 disputeEnd,bool triggered,uint256 observedValue,address reporter)";
export const oracleAbi = parseAbi([
  "function eventCount() view returns (uint256)",
  "function eventIdAt(uint256) view returns (bytes32)",
  `function getEvent(bytes32) view returns (${eventTuple})`,
  "function unresolvedReports() view returns (uint256)",
  "function registerEvent(bytes32,uint64,uint64)",
  "function submitReport(bytes32,bool,uint256)",
  "function dispute(bytes32)",
  "function finalize(bytes32)",
  "function voidIfUnreported(bytes32)",
  "function emergencyVoid(bytes32)",
]);

export const calcAbi = parseAbi([
  "function quote(uint32,uint256,uint256) view returns (uint256,uint256,uint256)",
]);

export const settlementAbi = parseAbi([
  "function settle(uint256)",
  "event ClaimPaid(uint256 indexed policyId, address indexed holder, uint256 amount, address indexed caller)",
]);

export const treasuryAbi = parseAbi([
  "function paused() view returns (bool)",
  "function pause()",
  "function unpause()",
  "function totalFeesRecorded() view returns (uint256)",
  "function balance() view returns (uint256)",
]);

export const EVENT_STATUS = ["None", "Registered", "Reported", "Disputed", "Finalized", "Voided"] as const;
export const POLICY_STATUS = ["Active", "Paid", "Lapsed", "Refunded"] as const;
