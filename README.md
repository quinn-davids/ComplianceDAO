# ComplianceDAO

**Version:** 1.0.0

ComplianceDAO is a decentralized autonomous organization built on the Stacks blockchain using Clarity smart contracts. It governs the evolution of industry protocols, certification standards, and regulatory-alignment requirements. Members stake STX to join, submit proposals for new or updated compliance standards, vote within defined windows, and ratify standards that are tracked on-chain.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Architecture](#architecture)
- [Governance Parameters](#governance-parameters)
- [Contract Functions](#contract-functions)
  - [Membership](#membership)
  - [Proposals](#proposals)
  - [Voting](#voting)
  - [Read-Only Functions](#read-only-functions)
- [Error Codes](#error-codes)
- [Data Models](#data-models)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [Usage Examples](#usage-examples)
- [License](#license)

---

## Overview

ComplianceDAO enables stakeholders to collaboratively define and maintain compliance standards through on-chain governance. The contract manages the full lifecycle of compliance standards: proposal, deliberation, ratification, amendment, and revocation. All governance actions are transparent and auditable on the Stacks blockchain.

---

## Features

- **Stake-based membership**: Members join the DAO by staking a minimum of 5 STX, aligning incentives with governance quality.
- **Proposal system**: Members can propose new standards, update existing ones, or revoke outdated standards.
- **Time-bound voting**: Each proposal has a voting window of approximately 1 day (~144 blocks at 10-minute block times).
- **Quorum and approval thresholds**: Proposals require 20% member participation and 51% approval to pass.
- **On-chain standard registry**: Approved proposals are automatically enacted, creating or modifying versioned compliance standards stored on-chain.
- **Treasury management**: Staked STX is held in the contract treasury and returned to members upon departure.
- **Member statistics tracking**: The contract tracks each member's proposal count and voting activity.

---

## Architecture

The contract is organized around four core data structures:

1. **Members** -- Principal-keyed map storing stake amount, join date, and activity metrics.
2. **Proposals** -- Integer-keyed map storing proposal metadata, vote tallies, and lifecycle status.
3. **Votes** -- Composite-keyed map (proposal ID + voter principal) recording individual votes.
4. **Standards** -- Integer-keyed map storing ratified compliance standards with versioning.

The proposal lifecycle follows this flow:

```
Member creates proposal --> Voting window opens (~144 blocks)
    --> Members cast votes --> Voting window closes
    --> Anyone calls finalize --> Quorum + approval checked
    --> If approved: standard is created/updated/revoked
    --> If rejected: proposal marked as rejected
```

---

## Governance Parameters

| Parameter            | Value       | Description                                      |
|----------------------|-------------|--------------------------------------------------|
| `MINIMUM_STAKE`      | 5,000,000   | 5 STX (in micro-STX) required to join             |
| `VOTING_PERIOD`      | 144 blocks  | Approximately 1 day at ~10-minute block times      |
| `QUORUM_PERCENT`     | 20%         | Minimum percentage of members that must vote       |
| `APPROVAL_THRESHOLD` | 51%         | Minimum percentage of votes that must be in favor  |

---

## Contract Functions

### Membership

#### `join-dao`

```
(define-public (join-dao))
```

**Parameters:** None

**Purpose:** Allows a user to join the DAO by staking the minimum required STX (5 STX). The stake is transferred to the contract and the caller is registered as a member. Fails if the caller is already a member or has insufficient balance.

**Returns:** `(ok true)` on success.

---

#### `leave-dao`

```
(define-public (leave-dao))
```

**Parameters:** None

**Purpose:** Allows a member to leave the DAO and reclaim their staked STX. The member's record is removed and the stake is returned. Membership count and treasury are decremented accordingly.

**Returns:** `(ok uint)` -- the amount of STX returned.

---

### Proposals

#### `create-proposal`

```
(define-public (create-proposal
    (title (string-ascii 80))
    (description (string-ascii 256))
    (proposal-type uint)
    (linked-standard-id uint)
))
```

**Parameters:**

| Name                 | Type              | Description                                                                 |
|----------------------|-------------------|-----------------------------------------------------------------------------|
| `title`              | `string-ascii 80` | Short title for the proposal                                                |
| `description`        | `string-ascii 256`| Detailed description of the proposed standard or change                     |
| `proposal-type`      | `uint`            | One of: `u1` (new standard), `u2` (update standard), `u3` (revoke standard)|
| `linked-standard-id` | `uint`            | ID of the existing standard (required for update/revoke; use `u0` for new)  |

**Purpose:** Submits a new governance proposal. Only DAO members may create proposals. For update or revoke proposals, the linked standard must exist. The voting window opens immediately and lasts for `VOTING_PERIOD` blocks.

**Returns:** `(ok uint)` -- the new proposal ID.

---

#### `finalize-proposal`

```
(define-public (finalize-proposal (proposal-id uint))
```

**Parameters:**

| Name          | Type   | Description                        |
|---------------|--------|------------------------------------|
| `proposal-id` | `uint` | The ID of the proposal to finalize |

**Purpose:** Finalizes a proposal after its voting period has ended. Anyone may call this function. The contract checks whether quorum was met (20% of members voted) and whether the approval threshold was reached (51% in favor). If both conditions are satisfied, the proposal is approved and the corresponding standard action is executed automatically. Otherwise, the proposal is marked as rejected.

**Returns:** `(ok true)` if approved, `(ok false)` if rejected.

---

### Voting

#### `vote`

```
(define-public (vote (proposal-id uint) (in-favor bool))
```

**Parameters:**

| Name          | Type   | Description                                    |
|---------------|--------|------------------------------------------------|
| `proposal-id` | `uint` | The ID of the proposal to vote on              |
| `in-favor`    | `bool` | `true` to vote for, `false` to vote against    |

**Purpose:** Casts a vote on an active proposal. Only DAO members may vote, and each member may vote only once per proposal. The vote must be cast before the proposal's voting window closes.

**Returns:** `(ok true)` on success.

---

### Read-Only Functions

#### `get-member`

```
(define-read-only (get-member (who principal)))
```

Returns the member record for a given principal, or `none` if not a member.

**Response shape:**
```
{
  stake: uint,
  joined-at: uint,
  proposals-created: uint,
  votes-cast: uint
}
```

---

#### `get-proposal`

```
(define-read-only (get-proposal (proposal-id uint)))
```

Returns the full proposal record for a given proposal ID, or `none` if not found.

**Response shape:**
```
{
  proposer: principal,
  title: (string-ascii 80),
  description: (string-ascii 256),
  proposal-type: uint,
  linked-standard-id: uint,
  status: uint,
  votes-for: uint,
  votes-against: uint,
  start-block: uint,
  end-block: uint,
  total-voters: uint
}
```

---

#### `get-vote`

```
(define-read-only (get-vote (proposal-id uint) (voter principal)))
```

Returns the vote record for a specific member on a specific proposal, or `none` if the member has not voted.

---

#### `get-standard`

```
(define-read-only (get-standard (standard-id uint)))
```

Returns the compliance standard record for a given standard ID, or `none` if not found.

**Response shape:**
```
{
  title: (string-ascii 80),
  description: (string-ascii 256),
  category: (string-ascii 40),
  version: uint,
  ratified-at: uint,
  proposal-id: uint,
  active: bool
}
```

---

#### `get-proposal-count`

```
(define-read-only (get-proposal-count))
```

Returns the total number of proposals that have been created.

---

#### `get-standard-count`

```
(define-read-only (get-standard-count))
```

Returns the total number of standards that have been ratified.

---

#### `get-member-count`

```
(define-read-only (get-member-count))
```

Returns the current number of DAO members.

---

#### `get-treasury-balance`

```
(define-read-only (get-treasury-balance))
```

Returns the total amount of STX held in the DAO treasury.

---

#### `is-voting-open`

```
(define-read-only (is-voting-open (proposal-id uint)))
```

Returns `true` if the proposal exists, has an active status, and the current block height is within the voting window. Returns `false` otherwise.

---

#### `get-dao-parameters`

```
(define-read-only (get-dao-parameters))
```

Returns the governance configuration of the DAO.

**Response shape:**
```
{
  minimum-stake: uint,
  voting-period: uint,
  quorum-percent: uint,
  approval-threshold: uint
}
```

---

## Error Codes

| Code   | Constant                 | Description                                          |
|--------|--------------------------|------------------------------------------------------|
| `u1000`| `ERR_UNAUTHORIZED`       | Caller is not authorized to perform this action      |
| `u1001`| `ERR_ALREADY_MEMBER`     | Caller is already a DAO member                       |
| `u1002`| `ERR_NOT_MEMBER`         | Caller is not a DAO member                           |
| `u1003`| `ERR_INSUFFICIENT_STAKE` | Caller does not have enough STX to meet the stake    |
| `u1004`| `ERR_PROPOSAL_NOT_FOUND` | The specified proposal ID does not exist              |
| `u1005`| `ERR_VOTING_CLOSED`      | The voting window for this proposal has closed        |
| `u1006`| `ERR_ALREADY_VOTED`      | Caller has already voted on this proposal             |
| `u1007`| `ERR_VOTING_NOT_ENDED`   | The voting period has not yet concluded               |
| `u1008`| `ERR_ALREADY_FINALIZED`  | The proposal has already been finalized               |
| `u1009`| `ERR_INVALID_INPUT`      | Invalid input parameter (e.g., unknown proposal type) |
| `u1010`| `ERR_TRANSFER_FAILED`    | STX transfer operation failed                         |
| `u1011`| `ERR_STANDARD_NOT_FOUND` | The specified standard ID does not exist              |
| `u1012`| `ERR_CANNOT_LEAVE`       | Member cannot leave the DAO at this time              |

---

## Data Models

### Proposal Types

| Value | Constant              | Description                          |
|-------|-----------------------|--------------------------------------|
| `u1`  | `TYPE_NEW_STANDARD`   | Create a new compliance standard     |
| `u2`  | `TYPE_UPDATE_STANDARD`| Update an existing standard          |
| `u3`  | `TYPE_REVOKE_STANDARD`| Revoke (deactivate) an existing standard |

### Proposal Statuses

| Value | Constant          | Description                        |
|-------|-------------------|------------------------------------|
| `u1`  | `STATUS_ACTIVE`   | Proposal is open for voting        |
| `u2`  | `STATUS_APPROVED` | Proposal passed and was enacted    |
| `u3`  | `STATUS_REJECTED` | Proposal failed to meet thresholds |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0 or later)
- [Stacks CLI](https://docs.stacks.co/) (for mainnet/testnet deployment)

### Setup

1. Install Clarinet if you have not already:

```bash
brew install hirosystems/tap/clarinet
```

Or via cargo:

```bash
cargo install clarinet-cli
```

2. Create a new Clarinet project:

```bash
clarinet new compliance-dao
cd compliance-dao
```

3. Add the contract to the project. Place the Clarity source file at:

```
contracts/compliance-dao.clar
```

4. Register the contract in `Clarinet.toml` under the `[contracts]` section:

```toml
[contracts.compliance-dao]
path = "contracts/compliance-dao.clar"
clarity_version = 2
epoch = 2.5
```

5. Verify the contract compiles:

```bash
clarinet check
```

---

## Testing

### Console Testing

Launch the Clarinet console to interact with the contract in a local simulated environment:

```bash
clarinet console
```

Example interactions in the console:

```clarity
;; Join the DAO as wallet_1
(contract-call? .compliance-dao join-dao)

;; Create a new standard proposal
(contract-call? .compliance-dao create-proposal
  "Data Privacy Standard v1"
  "Establishes baseline data privacy requirements for member organizations."
  u1
  u0
)

;; Vote in favor of proposal 1
(contract-call? .compliance-dao vote u1 true)

;; Check if voting is open
(contract-call? .compliance-dao is-voting-open u1)

;; After the voting period, finalize the proposal
(contract-call? .compliance-dao finalize-proposal u1)

;; Query the ratified standard
(contract-call? .compliance-dao get-standard u1)
```

### Unit Tests

Write unit tests in the `tests/` directory using Clarinet's testing framework. Create a test file at `tests/compliance-dao.test.ts`:

```bash
clarinet test
```

---

## Deployment

### Testnet Deployment

1. Configure your deployment plan in `deployments/default.testnet-plan.yaml` or generate one:

```bash
clarinet deployments generate --testnet
```

2. Ensure your deployer wallet is funded with testnet STX. You can obtain testnet STX from the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

3. Apply the deployment:

```bash
clarinet deployments apply --testnet
```

4. Monitor the deployment transaction in the [Stacks Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet Deployment

1. Generate a mainnet deployment plan:

```bash
clarinet deployments generate --mainnet
```

2. Review the deployment plan carefully. Ensure the deployer address has sufficient STX to cover transaction fees.

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

**Important:** The `CONTRACT_OWNER` is set to `tx-sender` at deployment time. The deploying wallet becomes the DAO admin. This cannot be changed after deployment.

---

## Usage Examples

### Joining the DAO

A user with at least 5 STX can join the DAO:

```clarity
(contract-call? 'SP...deployed-address.compliance-dao join-dao)
```

### Proposing a New Standard

A member can propose a new compliance standard:

```clarity
(contract-call? 'SP...deployed-address.compliance-dao create-proposal
  "SOC 2 Alignment Requirements"
  "Defines the minimum controls required for SOC 2 Type II alignment across member organizations."
  u1
  u0
)
```

### Updating an Existing Standard

To propose an update to standard ID `u1`:

```clarity
(contract-call? 'SP...deployed-address.compliance-dao create-proposal
  "SOC 2 Alignment Requirements v2"
  "Adds cloud-specific control mappings to the existing SOC 2 alignment standard."
  u2
  u1
)
```

### Revoking a Standard

To propose revoking standard ID `u1`:

```clarity
(contract-call? 'SP...deployed-address.compliance-dao create-proposal
  "Revoke SOC 2 v1"
  "SOC 2 v1 has been superseded by v2 and is no longer applicable."
  u3
  u1
)
```

---

## License

This project is unlicensed. Specify your preferred license before deploying to production.