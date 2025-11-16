
A blockchain-based thrift savings platform that enables groups to pool funds together through scheduled contributions and receive payouts in a rotating cycle.

## Overview

This smart contract manages a cooperative savings scheme where members contribute fixed amounts at regular intervals. Each cycle, one member receives the total pool amount. The system ensures transparency, automated collection, and guaranteed payout distribution.

## Core Features

### Member Management
- Register participants with contribution amounts
- Track membership status and eligibility
- Manage member balances and contribution history

### Contribution Cycles
- Define contribution periods (weekly, monthly, etc.)
- Automated collection tracking
- Enforce contribution deadlines
- Handle missed payments with penalties

### Payout Distribution
- Rotate payout recipients fairly
- Verify contribution requirements before payout
- Lock funds until distribution time
- Automated disbursement to eligible members

### Fund Security
- Pool funds held in contract escrow
- Withdrawal restrictions based on cycle status
- Emergency withdrawal mechanisms
- Transparent fund tracking

## How It Works

1. **Group Formation**: A coordinator creates a thrift group with specific parameters (contribution amount, cycle duration, member limit)

2. **Member Registration**: Participants join by staking an initial security deposit

3. **Contribution Phase**: Members contribute their fixed amount each cycle period

4. **Payout Phase**: After all contributions are collected, the designated recipient receives the pool total

5. **Cycle Rotation**: The next cycle begins with a new payout recipient

## Contract Functions

### Setup Functions
- `initialize-group`: Create a new thrift group
- `register-member`: Join an existing group
- `set-contribution-schedule`: Define payment intervals

### Operational Functions
- `make-contribution`: Submit your cycle payment
- `claim-payout`: Collect your turn's distribution
- `verify-contributions`: Check payment status
- `rotate-cycle`: Move to next payout recipient

### Query Functions
- `get-group-info`: Retrieve group parameters
- `get-member-status`: Check individual standing
- `get-current-cycle`: View active cycle details
- `get-pool-balance`: See total funds collected

## Security Features

- Minimum contribution enforcement
- Time-locked payouts
- Penalty system for missed payments
- No external dependencies
- Immutable group parameters once started

## Use Cases

- Community savings circles
- Peer-to-peer lending alternatives
- Rotating credit associations
- Group investment pooling
- Microfinance cooperatives

## Technical Specifications

- **Language**: Clarity
- **Blockchain**: Stacks
- **Token Standard**: Native STX
- **Architecture**: Single contract design
- **Dependencies**: None

## Development

Built with Clarinet for local development and testing.

### Commands
```bash
clarinet check          # Validate syntax
clarinet test          # Run test suite
clarinet console       # Interactive REPL
```

## License

MIT License
