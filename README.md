### Randomized Prize Distribution Smart Contract

A secure Clarity smart contract for the Stacks blockchain that enables decentralized prize pool management with cryptographically secure random winner selection.

## Overview

This contract allows users to create and participate in prize pools where winners are selected through verifiable randomness using blockchain data. Perfect for raffles, lotteries, and community prize distributions.

## Key Features

- **Secure Random Selection**: Uses block height, timestamps, and nonce for verifiable randomness
- **Flexible Pool Creation**: Customizable entry fees, participant limits, and duration
- **Automatic Prize Distribution**: Winners receive prizes automatically minus platform fees
- **Emergency Controls**: Pool creators and contract owner can manage pools if needed
- **Fee Management**: Configurable platform fees (max 10%) with owner withdrawal
- **Participant Tracking**: Complete audit trail of all participants and winners


## Core Functions

### Pool Management

- `create-prize-pool(entry-fee, max-participants, duration-blocks)` - Create a new prize pool
- `join-pool(pool-id)` - Join an existing active pool
- `draw-winner(pool-id)` - Select winner after pool expires
- `auto-draw-if-full(pool-id)` - Automatically draw winner when pool reaches capacity


### Information Queries

- `get-pool-info(pool-id)` - Get complete pool details
- `get-pool-status(pool-id)` - Check if pool is active, full, or ready for drawing
- `is-user-participating(pool-id, user)` - Check if user joined specific pool
- `calculate-winner-prize(pool-id)` - Calculate prize amount after fees


### Administrative

- `emergency-close-pool(pool-id)` - Close pool (owner/creator only)
- `force-draw-winner(pool-id)` - Force winner selection (owner/creator only)
- `update-fee-rate(new-rate)` - Adjust platform fee (owner only)
- `withdraw-fees()` - Withdraw accumulated fees (owner only)


## Usage Example

```plaintext
;; Create a pool with 1 STX entry fee, max 10 participants, lasting 144 blocks (~24 hours)
(contract-call? .prize-contract create-prize-pool u1000000 u10 u144)

;; Join pool #1
(contract-call? .prize-contract join-pool u1)

;; Draw winner after expiration
(contract-call? .prize-contract draw-winner u1)
```

## Security Features

- **Access Controls**: Owner-only functions for critical operations
- **Input Validation**: Comprehensive checks on all parameters
- **Balance Verification**: Ensures users have sufficient funds before joining
- **Reentrancy Protection**: Safe transfer patterns throughout
- **Emergency Stops**: Ability to halt problematic pools


## Error Codes

- `u100` - Unauthorized access
- `u101` - Insufficient funds
- `u102` - Invalid amount/parameter
- `u103` - No active pool
- `u104` - Already participated
- `u105` - Pool not ready for action
- `u106` - Invalid pool ID
- `u107` - No participants in pool


## Deployment

1. Deploy contract to Stacks blockchain
2. Set initial fee rate (default 5%)
3. Contract owner can create first pools or allow community creation
4. Users can immediately start creating and joining pools


## Technical Notes

- Minimum entry fee: 1 STX (1,000,000 microSTX)
- Maximum participants per pool: 100
- Maximum pool duration: ~1 year (52,560 blocks)
- Platform fee range: 0-10%
- Random generation uses block data + nonce for security


This contract provides a robust foundation for decentralized prize distribution with strong security guarantees and flexible configuration options.