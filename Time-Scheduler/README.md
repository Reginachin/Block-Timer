# ChronoVault - Advanced Time-Locked STX Transfer Protocol

## Overview

ChronoVault is a sophisticated decentralized escrow protocol that enables secure scheduling of future STX transfers on the Stacks blockchain. Users can lock STX tokens in escrow with automatic execution at predetermined block heights, providing trustless time-delayed payments, savings plans, and automated treasury management.

## Features

- **Time-locked transfers**: Schedule STX transfers to execute at specific future block heights
- **Trustless escrow**: Funds are held securely in the smart contract until execution conditions are met
- **Flexible cancellation**: Transfer originators and administrators can cancel pending transfers
- **Batch execution**: Execute multiple transfers in a single transaction for gas efficiency
- **Comprehensive security**: Multiple validation layers and emergency controls
- **Transfer tracking**: Detailed lifecycle tracking for both individual users and institutions
- **Administrative controls**: Protocol-level pause functionality and emergency interventions

## Contract Architecture

### Core Components

1. **Transfer Registry**: Primary storage for all scheduled transfers
2. **User Statistics**: Secondary index tracking user transfer counts
3. **Administrative Controls**: Protocol governance and emergency functions
4. **Validation Layer**: Comprehensive input and state validation

### Key Constants

- `minimum-block-delay`: Minimum blocks required before execution (1 block)
- `max-memo-length`: Maximum length for transfer memos (34 characters)

## Public Functions

### Transfer Management

#### `schedule-stx-transfer`
Creates a new time-locked STX transfer.

**Parameters:**
- `recipient-principal` (principal): The address that will receive the STX
- `amount-to-lock` (uint): Amount of STX to lock in escrow
- `block-delay` (uint): Number of blocks to wait before execution is possible
- `optional-memo` (optional string-utf8 34): Optional memo for the transfer

**Returns:** Transfer ID (uint)

#### `execute-time-locked-transfer`
Executes a matured time-locked transfer.

**Parameters:**
- `transfer-id` (uint): ID of the transfer to execute

**Returns:** Boolean success indicator

#### `batch-execute-transfers`
Executes multiple transfers in a single transaction.

**Parameters:**
- `transfer-id-list` (list 10 uint): List of transfer IDs to execute (max 10)

**Returns:** List of execution results

### Cancellation Functions

#### `cancel-pending-transfer`
Cancels a pending transfer and refunds the originator.

**Parameters:**
- `transfer-id` (uint): ID of the transfer to cancel

**Authorization:** Transfer originator or contract administrator

#### `emergency-cancel-any-transfer`
Administrative function to cancel any transfer.

**Parameters:**
- `transfer-id` (uint): ID of the transfer to cancel

**Authorization:** Contract administrator only

### Query Functions

#### `get-transfer-information`
Retrieves comprehensive details for a specific transfer.

**Parameters:**
- `transfer-id` (uint): Transfer ID to query

**Returns:** Transfer record containing all details

#### `can-execute-transfer`
Checks if a transfer is eligible for execution.

**Parameters:**
- `transfer-id` (uint): Transfer ID to check

**Returns:** Boolean indicating execution eligibility

#### `get-blocks-until-execution`
Calculates remaining blocks until transfer can be executed.

**Parameters:**
- `transfer-id` (uint): Transfer ID to check

**Returns:** Number of blocks remaining (0 if ready for execution)

#### `get-user-transfer-statistics`
Gets the total number of transfers created by a user.

**Parameters:**
- `user-address` (principal): User address to query

**Returns:** Total transfer count

### Administrative Functions

#### `update-administrator`
Transfers administrative privileges to a new principal.

**Parameters:**
- `new-admin-principal` (principal): New administrator address

**Authorization:** Current administrator only

#### `toggle-protocol-status`
Toggles the protocol pause state for emergency maintenance.

**Authorization:** Administrator only

**Returns:** New pause state

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-UNAUTHORIZED-ACCESS | Caller lacks required permissions |
| u101 | ERR-INVALID-TARGET-BLOCK | Invalid execution block height |
| u102 | ERR-INSUFFICIENT-BALANCE | Insufficient STX balance |
| u103 | ERR-TRANSFER-NOT-FOUND | Transfer ID does not exist |
| u104 | ERR-ALREADY-EXECUTED | Transfer has already been executed |
| u105 | ERR-EXECUTION-TOO-EARLY | Execution attempted before target block |
| u106 | ERR-TRANSFER-FAILURE | STX transfer operation failed |
| u107 | ERR-INVALID-RECIPIENT | Invalid recipient address |
| u108 | ERR-INVALID-TRANSFER-ID | Invalid transfer ID provided |
| u109 | ERR-SELF-TRANSFER-PROHIBITED | Cannot transfer to self |

## Usage Examples

### Creating a Time-Locked Transfer

```clarity
;; Schedule 1000 STX to be sent in 100 blocks
(contract-call? .chronovault schedule-stx-transfer 
  'SP1234567890ABCDEF1234567890ABCDEF12345678
  u1000000  ;; 1000 STX (in microSTX)
  u100      ;; 100 blocks delay
  (some "Payment for services"))
```

### Executing a Transfer

```clarity
;; Execute transfer with ID 0
(contract-call? .chronovault execute-time-locked-transfer u0)
```

### Checking Transfer Status

```clarity
;; Check if transfer can be executed
(contract-call? .chronovault can-execute-transfer u0)

;; Get transfer details
(contract-call? .chronovault get-transfer-information u0)
```

### Canceling a Transfer

```clarity
;; Cancel transfer with ID 0 (must be originator or admin)
(contract-call? .chronovault cancel-pending-transfer u0)
```

## Security Considerations

### Validation Layers

1. **Protocol State Validation**: Ensures protocol is not paused during critical operations
2. **Input Validation**: Validates all parameters including addresses, amounts, and delays
3. **Authorization Checks**: Verifies caller permissions for restricted operations
4. **State Consistency**: Prevents double execution and invalid state transitions
5. **Balance Verification**: Ensures sufficient funds before locking STX

### Emergency Controls

- **Protocol Pause**: Administrators can pause all operations during emergencies
- **Emergency Cancellation**: Administrators can cancel any transfer if needed
- **Administrative Transfer**: Ownership can be transferred to new administrators

### Best Practices

1. Always verify transfer details before execution
2. Monitor block heights for execution timing
3. Use appropriate block delays for your use case
4. Keep memo information concise (max 34 characters)
5. Regularly check transfer status and execution eligibility

## Development and Testing

### Prerequisites

- Stacks blockchain development environment
- Clarity smart contract testing framework
- STX tokens for testing

### Deployment

1. Deploy the contract to your chosen Stacks network
2. Verify the initial administrator is set correctly
3. Test basic functionality with small amounts
4. Configure any additional administrative settings