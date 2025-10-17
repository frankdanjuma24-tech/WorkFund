
## Overview

WorkFund is a decentralized worker benefits system built on the Stacks blockchain using Clarity smart contracts. It enables workers to collectively pool resources to provide mutual benefits including healthcare, unemployment assistance, and emergency funds.

## System Architecture

The WorkFund system consists of two main smart contracts:

### 1. Worker Registry Contract (`worker-registry.clar`)
- Manages worker registration and profiles
- Tracks worker status, contribution history, and eligibility
- Handles worker verification and approval processes
- Maintains worker reputation and benefit usage tracking

### 2. Benefits Pool Contract (`benefits-pool.clar`)
- Manages the collective benefits fund
- Handles STX token deposits and distributions
- Processes benefit claims and approvals
- Implements voting mechanisms for benefit decisions
- Tracks pool statistics and fund allocation

## Core Features

### Worker Management
- **Registration**: Workers can register with basic profile information
- **Verification**: Admin approval system for new workers
- **Status Tracking**: Active, inactive, and suspended worker states
- **Contribution History**: Track individual worker contributions over time

### Benefits Pool Operations
- **Contributions**: Workers make regular STX contributions to the pool
- **Benefit Claims**: Workers can claim benefits based on eligibility
- **Emergency Funds**: Quick access to emergency assistance
- **Healthcare Pool**: Dedicated healthcare benefit allocations
- **Unemployment Support**: Temporary financial assistance for unemployed workers

### Governance
- **Voting System**: Workers vote on benefit allocations and policy changes
- **Proposal Management**: Submit and track benefit proposals
- **Admin Functions**: Contract owner oversight and emergency controls

## Smart Contract Functions

### Worker Registry
- `register-worker`: Register a new worker
- `update-worker-status`: Modify worker status
- `get-worker-info`: Retrieve worker profile data
- `verify-worker`: Admin function to approve workers

### Benefits Pool
- `contribute-to-pool`: Make STX contributions
- `claim-benefit`: Submit benefit claims
- `vote-on-proposal`: Participate in governance voting
- `process-claim`: Admin function to approve/deny claims

## Benefits Types

1. **Healthcare Benefits**: Medical expenses coverage
2. **Unemployment Assistance**: Temporary income support
3. **Emergency Relief**: Quick access to emergency funds
4. **Training & Development**: Professional development support

## Eligibility Requirements

- Minimum contribution period (90 days)
- Regular contribution history
- Active worker status
- No recent benefit abuse violations

## Security Features

- Multi-signature admin controls
- Contribution limits and cooldown periods
- Fraud prevention mechanisms
- Emergency pause functionality

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for testing
- Basic understanding of Clarity smart contracts

### Installation
1. Clone this repository
2. Run `clarinet check` to validate contracts
3. Use `clarinet console` for local testing
4. Deploy to testnet when ready

### Testing
```bash
# Check contract syntax
clarinet check

# Run test suite
clarinet test

# Start local development environment
clarinet integrate
```

## Contract Architecture

The system uses a two-contract architecture to separate concerns:

- **worker-registry.clar**: Handles all worker-related data and operations
- **benefits-pool.clar**: Manages the financial pool and benefit distributions

This separation ensures modularity, easier maintenance, and clear responsibility boundaries.

## Token Economics

- **Contribution Model**: Regular percentage-based contributions from worker earnings
- **Benefit Multipliers**: Benefits scaled based on contribution history
- **Pool Sustainability**: Automated reserve management and contribution adjustments

## Roadmap

- [ ] Multi-token support (beyond STX)
- [ ] Integration with DeFi protocols for yield generation
- [ ] Mobile app interface
- [ ] Cross-chain compatibility
- [ ] Advanced analytics and reporting

## Contributing

This project is open source. Please submit pull requests with tests and documentation for any new features.

## License

MIT License - see LICENSE file for details.

## Support

For support and questions, please open an issue in the project repository.