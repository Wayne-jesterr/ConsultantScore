# ConsultantScore

A decentralized consultant reputation oracle built on the Stacks blockchain using Clarity smart contracts. This system measures project success rates, client satisfaction, and industry expertise with portfolio-backed scoring and time-decay updates for accurate, transparent reputation tracking.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Data Structures](#data-structures)
- [Deployment](#deployment)
- [Security Considerations](#security-considerations)
- [Error Codes](#error-codes)
- [License](#license)

## Overview

ConsultantScore provides an on-chain reputation system for consultants operating in Web3 ecosystems. The contract tracks:

- **Project Success Rates**: Completed vs. failed project tracking
- **Client Satisfaction**: 1-5 star rating system with written feedback
- **Industry Expertise**: Per-industry scoring based on project history
- **Portfolio Evidence**: Hash-based verification of work samples
- **Time-Decay Scoring**: Scores naturally decay over time to reflect recent activity

## Features

### Core Functionality

- **Consultant Registration**: Self-service registration with initial reputation score
- **Project Lifecycle Management**: Create, complete, or fail projects with full audit trail
- **Multi-Dimensional Scoring**: Composite scores weighted across success rate (40%), satisfaction (35%), and expertise (25%)
- **Client Ratings**: Only project clients can rate completed work
- **Portfolio Verification**: Oracle-verified evidence hashes for work samples

### Reputation Mechanics

- **Initial Score**: All consultants start with a score of 500 (50.0 on a 0-100 scale)
- **Maximum Score**: 1000 (100.0)
- **Time Decay**: 5% reduction per 30-day period of inactivity (~4,320 blocks)
- **Weighted Composite**: Combines success rate, client satisfaction, and expertise

### Access Control

- **Contract Owner**: Can set oracle address and deactivate consultants
- **Authorized Oracle**: Can verify portfolio items and manage project states
- **Clients**: Can create projects, complete/fail their projects, and submit ratings
- **Consultants**: Can register, add portfolio items, and complete their own projects

## Technical Specifications

| Property | Value |
|----------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Score Range | 0-1000 (represents 0.0-100.0) |
| Rating Range | 1-5 stars |
| Decay Period | ~30 days (4,320 blocks) |
| Decay Factor | 95% retention per period |

### Weight Distribution

| Component | Weight |
|-----------|--------|
| Success Rate | 40% |
| Client Satisfaction | 35% |
| Industry Expertise | 25% |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v1.0.0 or later)
- [Node.js](https://nodejs.org/) (v16 or later)
- [npm](https://www.npmjs.com/) or [yarn](https://yarnpkg.com/)

### Setup

1. Clone the repository:

```bash
git clone https://github.com/your-org/ConsultantScore.git
cd ConsultantScore
```

2. Install dependencies:

```bash
cd ConsultantScore_contract
npm install
```

3. Verify the installation:

```bash
clarinet check
```

4. Run tests:

```bash
npm test
# or
clarinet test
```

## Usage

### Local Development

Start a local Clarinet console for interactive testing:

```bash
cd ConsultantScore_contract
clarinet console
```

### Example Workflows

#### Register a Consultant

```clarity
(contract-call? .ConsultantScore register-consultant u"Alice Smith")
```

#### Create a Project

```clarity
;; Client creates a project with a registered consultant
(contract-call? .ConsultantScore create-project
    'ST1CONSULTANT...
    u"Website Redesign"
    "web-development")
```

#### Complete and Rate a Project

```clarity
;; Mark project as completed (consultant, client, or oracle)
(contract-call? .ConsultantScore complete-project u1)

;; Rate the completed project (client only)
(contract-call? .ConsultantScore rate-project
    u1
    u5
    u"Excellent work, delivered on time!")
```

#### Check Consultant Score

```clarity
;; Get time-decay adjusted score
(contract-call? .ConsultantScore get-consultant-score 'ST1CONSULTANT...)

;; Get detailed score breakdown
(contract-call? .ConsultantScore get-score-breakdown 'ST1CONSULTANT...)
```

## Contract Functions

### Public Functions

#### Consultant Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `register-consultant` | `name: (string-utf8 100)` | Register as a new consultant |
| `deactivate-consultant` | `consultant-addr: principal` | Deactivate a consultant (owner/self) |
| `apply-decay` | `consultant-addr: principal` | Apply time decay to consultant's score |

#### Project Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `create-project` | `consultant-addr: principal, title: (string-utf8 200), industry: (string-ascii 50)` | Create a new project |
| `complete-project` | `project-id: uint` | Mark project as successfully completed |
| `fail-project` | `project-id: uint` | Mark project as failed |
| `rate-project` | `project-id: uint, rating: uint, feedback: (string-utf8 500)` | Rate a completed project (1-5) |

#### Portfolio Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `add-portfolio-item` | `project-id: uint, evidence-hash: (buff 32), description: (string-utf8 300)` | Add portfolio evidence |
| `verify-portfolio-item` | `consultant-addr: principal, project-id: uint` | Verify portfolio item (oracle only) |

#### Administration

| Function | Parameters | Description |
|----------|------------|-------------|
| `set-oracle` | `new-oracle: principal` | Set authorized oracle address (owner only) |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-consultant` | `consultant-addr: principal` | Full consultant profile |
| `get-consultant-score` | `consultant-addr: principal` | Time-decay adjusted score |
| `get-project` | `project-id: uint` | Project details |
| `get-expertise` | `consultant-addr: principal, industry: (string-ascii 50)` | Industry expertise score |
| `get-portfolio-item` | `consultant-addr: principal, project-id: uint` | Portfolio item details |
| `get-client-relationship` | `client-addr: principal, consultant-addr: principal` | Client-consultant history |
| `get-success-rate` | `consultant-addr: principal` | Success rate percentage (0-100) |
| `get-average-rating` | `consultant-addr: principal` | Average rating (x10 for precision) |
| `get-total-consultants` | - | Total registered consultants |
| `get-next-project-id` | - | Next project ID |
| `get-oracle` | - | Current oracle address |
| `is-consultant-active` | `consultant-addr: principal` | Check if consultant is active |
| `get-score-breakdown` | `consultant-addr: principal` | Detailed score component breakdown |

## Data Structures

### Consultant Profile

```clarity
{
    name: (string-utf8 100),
    registered-at: uint,
    total-projects: uint,
    successful-projects: uint,
    failed-projects: uint,
    total-ratings: uint,
    rating-sum: uint,
    composite-score: uint,
    last-activity-block: uint,
    is-active: bool
}
```

### Project Record

```clarity
{
    consultant: principal,
    client: principal,
    title: (string-utf8 200),
    industry: (string-ascii 50),
    created-at: uint,
    completed-at: uint,
    status: (string-ascii 20),  ;; "active", "completed", "failed", "cancelled"
    client-rating: uint,
    client-feedback: (string-utf8 500),
    is-rated: bool
}
```

### Industry Expertise

```clarity
{
    score: uint,
    projects-count: uint,
    last-updated: uint
}
```

### Portfolio Item

```clarity
{
    evidence-hash: (buff 32),
    description: (string-utf8 300),
    verified: bool
}
```

## Deployment

### Testnet Deployment

1. Configure your Stacks wallet in Clarinet settings:

```bash
cd ConsultantScore_contract
clarinet deployments generate --testnet
```

2. Deploy to testnet:

```bash
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

### Mainnet Deployment

1. Generate mainnet deployment plan:

```bash
clarinet deployments generate --mainnet
```

2. Review and update the deployment configuration in `deployments/default.mainnet-plan.yaml`

3. Deploy to mainnet (requires STX for transaction fees):

```bash
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment Configuration

After deployment, the contract owner should:

1. Set up the authorized oracle address:

```clarity
(contract-call? .ConsultantScore set-oracle 'SP1ORACLE...)
```

2. Verify the deployment:

```clarity
(contract-call? .ConsultantScore get-oracle)
(contract-call? .ConsultantScore get-total-consultants)
```

## Security Considerations

### Access Control

- **Owner-Only Functions**: Only the contract deployer can set the oracle address and force-deactivate consultants
- **Oracle Authorization**: Portfolio verification requires oracle approval to prevent fraudulent evidence
- **Self-Rating Prevention**: Consultants cannot create projects with themselves as the client (ERR-SELF-RATING)
- **Client-Only Ratings**: Only the original project client can submit ratings

### Data Integrity

- **Immutable History**: Project records cannot be deleted, ensuring audit trail integrity
- **One-Time Ratings**: Projects can only be rated once to prevent score manipulation
- **Status Validation**: Project completion/failure requires "active" status

### Score Manipulation Resistance

- **Time Decay**: Inactive consultants see score degradation, preventing abandoned high-score accounts
- **Weighted Scoring**: Multiple factors prevent gaming through a single metric
- **Evidence Verification**: Portfolio items require oracle verification

### Recommendations

1. **Oracle Security**: Use a multisig or DAO-controlled oracle address for production
2. **Rate Limiting**: Consider implementing cooldown periods for project creation
3. **Dispute Resolution**: Build off-chain arbitration for contested ratings
4. **Upgrade Path**: Plan for contract upgrades via proxy patterns if needed

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks permission for this action |
| u101 | ERR-CONSULTANT-NOT-FOUND | Consultant address not registered |
| u102 | ERR-CONSULTANT-EXISTS | Consultant already registered |
| u103 | ERR-PROJECT-NOT-FOUND | Project ID does not exist |
| u104 | ERR-PROJECT-EXISTS | Project already exists |
| u105 | ERR-INVALID-RATING | Rating outside valid range (1-5) |
| u106 | ERR-INVALID-SCORE | Score outside valid range |
| u107 | ERR-NOT-CLIENT | Caller is not the project client |
| u108 | ERR-PROJECT-ALREADY-RATED | Project has already been rated |
| u109 | ERR-PROJECT-NOT-COMPLETED | Project must be completed before rating |
| u110 | ERR-INVALID-INDUSTRY | Invalid industry identifier |
| u111 | ERR-SELF-RATING | Consultant cannot be their own client |

## License

This project is licensed under the MIT License. See the LICENSE file for details.

---

Built with Clarity on the Stacks blockchain.
