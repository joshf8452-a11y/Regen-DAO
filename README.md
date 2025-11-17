# Regen-DAO 🌱

Regen-DAO is a simple on-chain governance contract written in Clarity.  
Members join the DAO, create proposals, vote on them, and execute successful proposals once voting ends.

---

## Contract Overview 🧩

**Contract name**

- `regen-dao`

**Core ideas**

- Accounts join the DAO and receive voting power.
- Members can create proposals with a title, description, and voting period.
- During the voting window, members cast votes **for** or **against**.
- After the voting window, proposals can be executed if quorum and majority are met.

This implementation tracks governance state only; it does not move STX or tokens.

---

## Data Model 📊

### Members

Stored in `members`:

- `account: principal` (key)
- `id: uint` – sequential identifier
- `voting-power: uint` – voting weight (currently `u1` for all new members)
- `joined-at: uint` – `stacks-block-height` when they joined
- `active: bool` – whether the member can participate

### Proposals

Stored in `proposals`:

- `id: uint` (key)
- `creator: principal`
- `title: (buff 80)`
- `description: (buff 400)`
- `created-at: uint`
- `start-height: uint`
- `end-height: uint`
- `for-votes: uint`
- `against-votes: uint`
- `executed: bool`
- `canceled: bool`

### Votes

Stored in `proposal-votes`:

- key: `{ proposal-id: uint, voter: principal }`
- value: `{ support: bool, voting-power: uint }`

This ensures one vote per member per proposal.

---

## Public Functions ⚙️

### `join-dao`

```clarity
(define-public (join-dao) ...)
```

- Adds `tx-sender` as a member with `voting-power = u1` if not already a member.
- Returns `(ok true)` on first join, `(ok false)` if already joined.

Example (Clarinet console):

```clarity
(contract-call? .regen-dao join-dao)
```

---

### `set-member-active`

```clarity
(define-public (set-member-active (account principal) (active bool)) ...)
```

- Intended to be called by the contract principal to activate/deactivate a member.

---

### `create-proposal`

```clarity
(define-public (create-proposal (title (buff 80)) (description (buff 400)) (voting-period uint)) ...)
```

- Only `active` members can create proposals.
- `start-height` is the current `stacks-block-height`.
- `end-height` is `stacks-block-height + voting-period`.
- Returns `(ok proposal-id)` on success.

Example:

```clarity
(contract-call? .regen-dao create-proposal 0x7469746c65 0x64657363 u10)
```

---

### `vote`

```clarity
(define-public (vote (proposal-id uint) (support bool)) ...)
```

- Only active members with positive `voting-power` can vote.
- Only allowed between `start-height` and `end-height`.
- One vote per member per proposal.
- If `support` is `true`, `for-votes` increases; otherwise `against-votes` increases.

Example:

```clarity
(contract-call? .regen-dao vote u1 true)
```

---

### `cancel-proposal`

```clarity
(define-public (cancel-proposal (proposal-id uint)) ...)
```

- Only the `creator` of the proposal can cancel it.
- Refuses to cancel already executed or canceled proposals.

---

### `execute-proposal`

```clarity
(define-public (execute-proposal (proposal-id uint)) ...)
```

- Can be called after `end-height`.
- Checks a minimum quorum (`min-quorum`, currently `u1`).
- Checks if `for-votes > against-votes`.
- Marks proposal as `executed = true` when successful.

Note: This contract does not execute external actions; execution simply marks governance outcome on-chain.

---

## Read-only Functions 🔍

```clarity
(define-read-only (get-member (account principal)) ...)
(define-read-only (get-member-count) ...)
(define-read-only (get-proposal (proposal-id uint)) ...)
(define-read-only (get-proposal-count) ...)
(define-read-only (get-proposal-status (proposal-id uint)) ...)
(define-read-only (get-vote (proposal-id uint) (voter principal)) ...)
(define-read-only (get-proposal-tallies (proposal-id uint)) ...)
(define-read-only (get-current-height) ...)
```

Examples:

```clarity
(contract-call? .regen-dao get-member tx-sender)
(contract-call? .regen-dao get-proposal u1)
(contract-call? .regen-dao get-proposal-count)
(contract-call? .regen-dao get-proposal-status u1)
(contract-call? .regen-dao get-proposal-tallies u1)
(contract-call? .regen-dao get-current-height)
```

`get-proposal-status` and `get-proposal-tallies` return `none` if the proposal does not exist, and `(some ...)` when it does.

---

## Setup & Usage 🚀

1. **Create a new Clarinet project**

   ```bash
   clarinet new regen-dao
   ```

2. **Add the contract**

   - Save the Clarity contract as:
     - `contracts/regen-dao.clar`
   - Add to `Clarinet.toml`:

     ```toml
     [contracts.regen-dao]
     path = "contracts/regen-dao.clar"
     epoch = "latest"
     ```

3. **Normalize line endings (Windows / PowerShell)**

   ```powershell
   (Get-Content "contracts/regen-dao.clar" -Raw).Replace("`r`n", "`n") | Set-Content "contracts/regen-dao.clar" -NoNewline
   ```

4. **Check the contract**

   ```bash
   clarinet check
   ```

5. **Interact via Clarinet console**

   ```bash
   clarinet console
   ```

   Example flow:

   ```clarity
   (contract-call? .regen-dao join-dao)
   (contract-call? .regen-dao create-proposal 0x7469746c65 0x64657363 u10)
   (contract-call? .regen-dao vote u1 true)
   (contract-call? .regen-dao get-proposal-tallies u1)
   ```

---

## Notes 📝

- Uses `stacks-block-height` instead of the deprecated `block-height`.
- Does not integrate with tokens; it only records governance decisions on-chain.
- You can extend this with token-weighted voting, multiple voting classes, or executable actions that call into other contracts.
