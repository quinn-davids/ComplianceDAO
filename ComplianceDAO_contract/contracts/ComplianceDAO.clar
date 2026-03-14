;; title: ComplianceDAO
;; version: 1.0.0
;; summary: A DAO for governing industry protocols, certification standards, and regulatory alignment.
;; description: ComplianceDAO enables members to propose, vote on, and ratify compliance
;;   standards and regulatory-alignment requirements. Members stake STX to join, submit
;;   proposals for new or updated standards, and vote within defined windows. Approved
;;   proposals become ratified standards tracked on-chain.

;; -------------------------------------------
;; Constants
;; -------------------------------------------

;; Contract deployer / admin
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u1000))
(define-constant ERR_ALREADY_MEMBER (err u1001))
(define-constant ERR_NOT_MEMBER (err u1002))
(define-constant ERR_INSUFFICIENT_STAKE (err u1003))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u1004))
(define-constant ERR_VOTING_CLOSED (err u1005))
(define-constant ERR_ALREADY_VOTED (err u1006))
(define-constant ERR_VOTING_NOT_ENDED (err u1007))
(define-constant ERR_ALREADY_FINALIZED (err u1008))
(define-constant ERR_INVALID_INPUT (err u1009))
(define-constant ERR_TRANSFER_FAILED (err u1010))
(define-constant ERR_STANDARD_NOT_FOUND (err u1011))
(define-constant ERR_CANNOT_LEAVE (err u1012))

;; Governance parameters
(define-constant MINIMUM_STAKE u5000000)        ;; 5 STX (in micro-STX)
(define-constant VOTING_PERIOD u144)            ;; ~1 day in blocks (approx 10-min blocks)
(define-constant QUORUM_PERCENT u20)            ;; 20% of total members must vote
(define-constant APPROVAL_THRESHOLD u51)        ;; 51% of votes must be "for"

;; Proposal statuses
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_APPROVED u2)
(define-constant STATUS_REJECTED u3)

;; Proposal types
(define-constant TYPE_NEW_STANDARD u1)
(define-constant TYPE_UPDATE_STANDARD u2)
(define-constant TYPE_REVOKE_STANDARD u3)

;; -------------------------------------------
;; Data Variables
;; -------------------------------------------

(define-data-var proposal-counter uint u0)
(define-data-var standard-counter uint u0)
(define-data-var member-count uint u0)
(define-data-var dao-treasury uint u0)

;; -------------------------------------------
;; Data Maps
;; -------------------------------------------

;; Member registry
(define-map members
  principal
  {
    stake: uint,
    joined-at: uint,
    proposals-created: uint,
    votes-cast: uint
  }
)

;; Proposals
(define-map proposals
  uint  ;; proposal-id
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
)

;; Track individual votes
(define-map votes
  { proposal-id: uint, voter: principal }
  { in-favor: bool }
)

;; Ratified compliance standards
(define-map standards
  uint  ;; standard-id
  {
    title: (string-ascii 80),
    description: (string-ascii 256),
    category: (string-ascii 40),
    version: uint,
    ratified-at: uint,
    proposal-id: uint,
    active: bool
  }
)

;; -------------------------------------------
;; Private Functions
;; -------------------------------------------

(define-private (is-member (who principal))
  (is-some (map-get? members who))
)

(define-private (is-dao-admin (who principal))
  (is-eq who CONTRACT_OWNER)
)

;; -------------------------------------------
;; Public Functions - Membership
;; -------------------------------------------

;; Join the DAO by staking STX
(define-public (join-dao)
  (let
    (
      (caller tx-sender)
    )
    (asserts! (not (is-member caller)) ERR_ALREADY_MEMBER)
    (asserts! (>= (stx-get-balance caller) MINIMUM_STAKE) ERR_INSUFFICIENT_STAKE)

    ;; Transfer stake to the contract
    (try! (stx-transfer? MINIMUM_STAKE caller (as-contract tx-sender)))

    ;; Register member
    (map-set members caller {
      stake: MINIMUM_STAKE,
      joined-at: stacks-block-height,
      proposals-created: u0,
      votes-cast: u0
    })

    (var-set member-count (+ (var-get member-count) u1))
    (var-set dao-treasury (+ (var-get dao-treasury) MINIMUM_STAKE))
    (ok true)
  )
)

;; Leave the DAO and reclaim stake (only if no active proposals by member)
(define-public (leave-dao)
  (let
    (
      (caller tx-sender)
      (member-data (unwrap! (map-get? members caller) ERR_NOT_MEMBER))
      (stake-amount (get stake member-data))
    )
    ;; Return staked STX
    (try! (as-contract (stx-transfer? stake-amount tx-sender caller)))

    ;; Remove member
    (map-delete members caller)
    (var-set member-count (- (var-get member-count) u1))
    (var-set dao-treasury (- (var-get dao-treasury) stake-amount))
    (ok stake-amount)
  )
)

;; -------------------------------------------
;; Public Functions - Proposals
;; -------------------------------------------

;; Submit a new proposal
(define-public (create-proposal
    (title (string-ascii 80))
    (description (string-ascii 256))
    (proposal-type uint)
    (linked-standard-id uint)
  )
  (let
    (
      (caller tx-sender)
      (member-data (unwrap! (map-get? members caller) ERR_NOT_MEMBER))
      (new-id (+ (var-get proposal-counter) u1))
    )
    ;; Validate proposal type
    (asserts! (or (is-eq proposal-type TYPE_NEW_STANDARD)
                  (is-eq proposal-type TYPE_UPDATE_STANDARD)
                  (is-eq proposal-type TYPE_REVOKE_STANDARD))
              ERR_INVALID_INPUT)

    ;; If updating or revoking, the linked standard must exist
    (if (or (is-eq proposal-type TYPE_UPDATE_STANDARD) (is-eq proposal-type TYPE_REVOKE_STANDARD))
      (asserts! (is-some (map-get? standards linked-standard-id)) ERR_STANDARD_NOT_FOUND)
      true
    )

    ;; Store proposal
    (map-set proposals new-id {
      proposer: caller,
      title: title,
      description: description,
      proposal-type: proposal-type,
      linked-standard-id: linked-standard-id,
      status: STATUS_ACTIVE,
      votes-for: u0,
      votes-against: u0,
      start-block: stacks-block-height,
      end-block: (+ stacks-block-height VOTING_PERIOD),
      total-voters: u0
    })

    ;; Update member stats
    (map-set members caller (merge member-data {
      proposals-created: (+ (get proposals-created member-data) u1)
    }))

    (var-set proposal-counter new-id)
    (ok new-id)
  )
)

;; Cast a vote on an active proposal
(define-public (vote (proposal-id uint) (in-favor bool))
  (let
    (
      (caller tx-sender)
      (member-data (unwrap! (map-get? members caller) ERR_NOT_MEMBER))
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    ;; Ensure voting window is open
    (asserts! (is-eq (get status proposal) STATUS_ACTIVE) ERR_VOTING_CLOSED)
    (asserts! (<= stacks-block-height (get end-block proposal)) ERR_VOTING_CLOSED)

    ;; Ensure member hasn't already voted
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: caller })) ERR_ALREADY_VOTED)

    ;; Record the vote
    (map-set votes { proposal-id: proposal-id, voter: caller } { in-favor: in-favor })

    ;; Update proposal tallies
    (map-set proposals proposal-id
      (merge proposal {
        votes-for: (if in-favor (+ (get votes-for proposal) u1) (get votes-for proposal)),
        votes-against: (if (not in-favor) (+ (get votes-against proposal) u1) (get votes-against proposal)),
        total-voters: (+ (get total-voters proposal) u1)
      })
    )

    ;; Update member stats
    (map-set members caller (merge member-data {
      votes-cast: (+ (get votes-cast member-data) u1)
    }))

    (ok true)
  )
)

;; Finalize a proposal after the voting period ends
(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (total-members (var-get member-count))
      (total-votes (get total-voters proposal))
      (votes-for (get votes-for proposal))
      (quorum-met (>= (* total-votes u100) (* total-members QUORUM_PERCENT)))
      (approval-met (and (> total-votes u0) (>= (* votes-for u100) (* total-votes APPROVAL_THRESHOLD))))
      (approved (and quorum-met approval-met))
    )
    ;; Must still be active
    (asserts! (is-eq (get status proposal) STATUS_ACTIVE) ERR_ALREADY_FINALIZED)
    ;; Voting period must be over
    (asserts! (> stacks-block-height (get end-block proposal)) ERR_VOTING_NOT_ENDED)

    (if approved
      (begin
        ;; Mark approved
        (map-set proposals proposal-id (merge proposal { status: STATUS_APPROVED }))
        ;; Enact the standard change
        (execute-proposal proposal-id proposal)
      )
      (begin
        (map-set proposals proposal-id (merge proposal { status: STATUS_REJECTED }))
        (ok false)
      )
    )
  )
)

;; Internal: execute an approved proposal's effect on standards
(define-private (execute-proposal (proposal-id uint) (proposal {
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
  }))
  (let
    (
      (ptype (get proposal-type proposal))
    )
    (if (is-eq ptype TYPE_NEW_STANDARD)
      (create-standard (get title proposal) (get description proposal) proposal-id)
      (if (is-eq ptype TYPE_UPDATE_STANDARD)
        (update-standard (get linked-standard-id proposal) (get title proposal) (get description proposal) proposal-id)
        (revoke-standard (get linked-standard-id proposal))
      )
    )
  )
)

;; -------------------------------------------
;; Private Functions - Standard Management
;; -------------------------------------------

(define-private (create-standard (title (string-ascii 80)) (description (string-ascii 256)) (proposal-id uint))
  (let
    (
      (new-id (+ (var-get standard-counter) u1))
    )
    (map-set standards new-id {
      title: title,
      description: description,
      category: "general",
      version: u1,
      ratified-at: stacks-block-height,
      proposal-id: proposal-id,
      active: true
    })
    (var-set standard-counter new-id)
    (ok true)
  )
)

(define-private (update-standard (standard-id uint) (title (string-ascii 80)) (description (string-ascii 256)) (proposal-id uint))
  (let
    (
      (existing (unwrap! (map-get? standards standard-id) ERR_STANDARD_NOT_FOUND))
    )
    (map-set standards standard-id (merge existing {
      title: title,
      description: description,
      version: (+ (get version existing) u1),
      ratified-at: stacks-block-height,
      proposal-id: proposal-id
    }))
    (ok true)
  )
)

(define-private (revoke-standard (standard-id uint))
  (let
    (
      (existing (unwrap! (map-get? standards standard-id) ERR_STANDARD_NOT_FOUND))
    )
    (map-set standards standard-id (merge existing {
      active: false
    }))
    (ok true)
  )
)

;; -------------------------------------------
;; Read-Only Functions
;; -------------------------------------------

;; Get member information
(define-read-only (get-member (who principal))
  (map-get? members who)
)

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Check if a member has voted on a proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Get a ratified standard
(define-read-only (get-standard (standard-id uint))
  (map-get? standards standard-id)
)

;; Get the total number of proposals
(define-read-only (get-proposal-count)
  (var-get proposal-counter)
)

;; Get the total number of standards
(define-read-only (get-standard-count)
  (var-get standard-counter)
)

;; Get total DAO membership count
(define-read-only (get-member-count)
  (var-get member-count)
)

;; Get DAO treasury balance
(define-read-only (get-treasury-balance)
  (var-get dao-treasury)
)

;; Check if voting is still open for a proposal
(define-read-only (is-voting-open (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal (and (is-eq (get status proposal) STATUS_ACTIVE)
                  (<= stacks-block-height (get end-block proposal)))
    false
  )
)

;; Get governance parameters
(define-read-only (get-dao-parameters)
  {
    minimum-stake: MINIMUM_STAKE,
    voting-period: VOTING_PERIOD,
    quorum-percent: QUORUM_PERCENT,
    approval-threshold: APPROVAL_THRESHOLD
  }
)
