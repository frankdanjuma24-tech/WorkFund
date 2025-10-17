;; title: benefits-pool
;; version: 1.0.0
;; summary: Collective benefits pool management system for WorkFund
;; description: Handles STX contributions, benefit distributions, claims processing, and governance voting

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant WORKER_REGISTRY_CONTRACT 'ST1HTBVD3JG9C05J7HBJTHGR0GGW7KXW28M5JS8QE.worker-registry)

;; Error constants
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_INSUFFICIENT_FUNDS (err u201))
(define-constant ERR_INVALID_AMOUNT (err u202))
(define-constant ERR_WORKER_NOT_ELIGIBLE (err u203))
(define-constant ERR_CLAIM_NOT_FOUND (err u204))
(define-constant ERR_CLAIM_ALREADY_PROCESSED (err u205))
(define-constant ERR_POOL_PAUSED (err u206))
(define-constant ERR_INVALID_BENEFIT_TYPE (err u207))
(define-constant ERR_COOLDOWN_PERIOD (err u208))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u209))
(define-constant ERR_ALREADY_VOTED (err u210))
(define-constant ERR_VOTING_ENDED (err u211))

;; Benefit type constants
(define-constant BENEFIT_HEALTHCARE "healthcare")
(define-constant BENEFIT_UNEMPLOYMENT "unemployment")
(define-constant BENEFIT_EMERGENCY "emergency")
(define-constant BENEFIT_TRAINING "training")

;; Claim status constants
(define-constant STATUS_PENDING "pending")
(define-constant STATUS_APPROVED "approved")
(define-constant STATUS_REJECTED "rejected")
(define-constant STATUS_PAID "paid")

;; Contribution limits and periods
(define-constant MIN_CONTRIBUTION u1000000) ;; 1 STX minimum
(define-constant MAX_CONTRIBUTION u100000000000) ;; 100,000 STX maximum
(define-constant CLAIM_COOLDOWN_BLOCKS u1440) ;; ~10 days
(define-constant PROPOSAL_VOTING_PERIOD u4320) ;; ~30 days

;; Benefit allocation percentages (out of 10000 for precision)
(define-constant HEALTHCARE_ALLOCATION u4000) ;; 40%
(define-constant UNEMPLOYMENT_ALLOCATION u3000) ;; 30%
(define-constant EMERGENCY_ALLOCATION u2000) ;; 20%
(define-constant TRAINING_ALLOCATION u1000) ;; 10%

;; data vars
(define-data-var total-pool-balance uint u0)
(define-data-var next-claim-id uint u1)
(define-data-var next-proposal-id uint u1)
(define-data-var pool-paused bool false)
(define-data-var emergency-reserve uint u0)

;; Benefit type balances
(define-data-var healthcare-pool uint u0)
(define-data-var unemployment-pool uint u0)
(define-data-var emergency-pool uint u0)
(define-data-var training-pool uint u0)

;; data maps
(define-map worker-contributions
  { worker-address: principal }
  {
    total-contributed: uint,
    last-contribution-block: uint,
    contribution-count: uint
  }
)

(define-map benefit-claims
  { claim-id: uint }
  {
    claimant: principal,
    benefit-type: (string-ascii 32),
    amount: uint,
    description: (string-ascii 256),
    claim-block: uint,
    status: (string-ascii 16),
    processed-by: (optional principal),
    processed-block: (optional uint),
    votes-for: uint,
    votes-against: uint
  }
)

(define-map worker-last-claim
  { worker-address: principal, benefit-type: (string-ascii 32) }
  { last-claim-block: uint }
)

(define-map governance-proposals
  { proposal-id: uint }
  {
    proposer: principal,
    title: (string-ascii 128),
    description: (string-ascii 512),
    proposal-type: (string-ascii 32),
    amount-requested: uint,
    creation-block: uint,
    voting-end-block: uint,
    votes-for: uint,
    votes-against: uint,
    status: (string-ascii 16),
    executed: bool
  }
)

(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  { vote: bool, vote-block: uint }
)

(define-map claim-votes
  { claim-id: uint, voter: principal }
  { vote: bool, vote-block: uint }
)

(define-map admins
  { admin-address: principal }
  { is-admin: bool }
)

;; Pool statistics
(define-map pool-stats
  { stat-key: (string-ascii 32) }
  { value: uint }
)

;; public functions

;; Initialize the benefits pool
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set admins { admin-address: CONTRACT_OWNER } { is-admin: true })
    (map-set pool-stats { stat-key: "total-claims" } { value: u0 })
    (map-set pool-stats { stat-key: "total-paid" } { value: u0 })
    (map-set pool-stats { stat-key: "total-contributors" } { value: u0 })
    (ok true)
  )
)

;; Contribute STX to the benefits pool
(define-public (contribute-to-pool (amount uint))
  (let
    (
      (current-balance (var-get total-pool-balance))
      (contribution-data (default-to { total-contributed: u0, last-contribution-block: u0, contribution-count: u0 }
                                     (map-get? worker-contributions { worker-address: tx-sender })))
    )
    (asserts! (not (var-get pool-paused)) ERR_POOL_PAUSED)
    (asserts! (>= amount MIN_CONTRIBUTION) ERR_INVALID_AMOUNT)
    (asserts! (<= amount MAX_CONTRIBUTION) ERR_INVALID_AMOUNT)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update pool balance
    (var-set total-pool-balance (+ current-balance amount))
    
    ;; Distribute to benefit pools
    (let
      (
        (healthcare-amount (/ (* amount HEALTHCARE_ALLOCATION) u10000))
        (unemployment-amount (/ (* amount UNEMPLOYMENT_ALLOCATION) u10000))
        (emergency-amount (/ (* amount EMERGENCY_ALLOCATION) u10000))
        (training-amount (/ (* amount TRAINING_ALLOCATION) u10000))
      )
      (var-set healthcare-pool (+ (var-get healthcare-pool) healthcare-amount))
      (var-set unemployment-pool (+ (var-get unemployment-pool) unemployment-amount))
      (var-set emergency-pool (+ (var-get emergency-pool) emergency-amount))
      (var-set training-pool (+ (var-get training-pool) training-amount))
    )
    
    ;; Update worker contribution data
    (map-set worker-contributions
      { worker-address: tx-sender }
      {
        total-contributed: (+ (get total-contributed contribution-data) amount),
        last-contribution-block: stacks-block-height,
        contribution-count: (+ (get contribution-count contribution-data) u1)
      }
    )
    
    ;; Update statistics
    (let
      (
        (current-contributors (default-to u0 (get value (map-get? pool-stats { stat-key: "total-contributors" }))))
      )
      (if (is-eq (get contribution-count contribution-data) u0)
        (map-set pool-stats { stat-key: "total-contributors" } { value: (+ current-contributors u1) })
        true
      )
    )
    
    (ok amount)
  )
)

;; Submit a benefit claim
(define-public (claim-benefit (benefit-type (string-ascii 32)) (amount uint) (description (string-ascii 256)))
  (let
    (
      (claim-id (var-get next-claim-id))
      (current-block stacks-block-height)
      (last-claim-data (map-get? worker-last-claim { worker-address: tx-sender, benefit-type: benefit-type }))
    )
    (asserts! (not (var-get pool-paused)) ERR_POOL_PAUSED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (is-valid-benefit-type benefit-type) ERR_INVALID_BENEFIT_TYPE)
    
    ;; Check eligibility (this would call worker-registry contract in real implementation)
    ;; For now, we'll assume basic validation
    (asserts! (is-eligible-worker tx-sender) ERR_WORKER_NOT_ELIGIBLE)
    
    ;; Check cooldown period
    (match last-claim-data
      claim-info
      (asserts! (>= (- current-block (get last-claim-block claim-info)) CLAIM_COOLDOWN_BLOCKS) ERR_COOLDOWN_PERIOD)
      true ;; No previous claims
    )
    
    ;; Check if sufficient funds in specific benefit pool
    (asserts! (>= (get-benefit-pool-balance benefit-type) amount) ERR_INSUFFICIENT_FUNDS)
    
    ;; Create claim record
    (map-set benefit-claims
      { claim-id: claim-id }
      {
        claimant: tx-sender,
        benefit-type: benefit-type,
        amount: amount,
        description: description,
        claim-block: current-block,
        status: STATUS_PENDING,
        processed-by: none,
        processed-block: none,
        votes-for: u0,
        votes-against: u0
      }
    )
    
    ;; Update claim ID counter
    (var-set next-claim-id (+ claim-id u1))
    
    ;; Update last claim tracking
    (map-set worker-last-claim
      { worker-address: tx-sender, benefit-type: benefit-type }
      { last-claim-block: current-block }
    )
    
    ;; Update statistics
    (let
      (
        (current-claims (default-to u0 (get value (map-get? pool-stats { stat-key: "total-claims" }))))
      )
      (map-set pool-stats { stat-key: "total-claims" } { value: (+ current-claims u1) })
    )
    
    (ok claim-id)
  )
)

;; Vote on a benefit claim
(define-public (vote-on-claim (claim-id uint) (support bool))
  (let
    (
      (claim-data (unwrap! (map-get? benefit-claims { claim-id: claim-id }) ERR_CLAIM_NOT_FOUND))
      (existing-vote (map-get? claim-votes { claim-id: claim-id, voter: tx-sender }))
    )
    (asserts! (is-none existing-vote) ERR_ALREADY_VOTED)
    (asserts! (is-eq (get status claim-data) STATUS_PENDING) ERR_CLAIM_ALREADY_PROCESSED)
    (asserts! (is-eligible-voter tx-sender) ERR_WORKER_NOT_ELIGIBLE)
    
    ;; Record vote
    (map-set claim-votes
      { claim-id: claim-id, voter: tx-sender }
      { vote: support, vote-block: stacks-block-height }
    )
    
    ;; Update vote counts
    (if support
      (map-set benefit-claims
        { claim-id: claim-id }
        (merge claim-data { votes-for: (+ (get votes-for claim-data) u1) })
      )
      (map-set benefit-claims
        { claim-id: claim-id }
        (merge claim-data { votes-against: (+ (get votes-against claim-data) u1) })
      )
    )
    
    (ok true)
  )
)

;; Process a benefit claim (admin function)
(define-public (process-claim (claim-id uint) (approve bool))
  (let
    (
      (claim-data (unwrap! (map-get? benefit-claims { claim-id: claim-id }) ERR_CLAIM_NOT_FOUND))
      (benefit-type (get benefit-type claim-data))
      (amount (get amount claim-data))
      (claimant (get claimant claim-data))
    )
    (asserts! (is-admin-or-owner tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status claim-data) STATUS_PENDING) ERR_CLAIM_ALREADY_PROCESSED)
    
    (if approve
      (begin
        ;; Check sufficient funds
        (asserts! (>= (get-benefit-pool-balance benefit-type) amount) ERR_INSUFFICIENT_FUNDS)
        
        ;; Transfer funds to claimant
        (try! (as-contract (stx-transfer? amount tx-sender claimant)))
        
        ;; Update benefit pool balance
        (update-benefit-pool-balance benefit-type (- (get-benefit-pool-balance benefit-type) amount))
        
        ;; Update total pool balance
        (var-set total-pool-balance (- (var-get total-pool-balance) amount))
        
        ;; Update statistics
        (let
          (
            (current-paid (default-to u0 (get value (map-get? pool-stats { stat-key: "total-paid" }))))
          )
          (map-set pool-stats { stat-key: "total-paid" } { value: (+ current-paid amount) })
        )
        
        ;; Mark as approved and paid
        (map-set benefit-claims
          { claim-id: claim-id }
          (merge claim-data {
            status: STATUS_PAID,
            processed-by: (some tx-sender),
            processed-block: (some stacks-block-height)
          })
        )
      )
      ;; Reject claim
      (map-set benefit-claims
        { claim-id: claim-id }
        (merge claim-data {
          status: STATUS_REJECTED,
          processed-by: (some tx-sender),
          processed-block: (some stacks-block-height)
        })
      )
    )
    
    (ok approve)
  )
)

;; Create governance proposal
(define-public (create-proposal (title (string-ascii 128)) (description (string-ascii 512)) 
                              (proposal-type (string-ascii 32)) (amount-requested uint))
  (let
    (
      (proposal-id (var-get next-proposal-id))
      (current-block stacks-block-height)
    )
    (asserts! (is-eligible-worker tx-sender) ERR_WORKER_NOT_ELIGIBLE)
    (asserts! (> (len title) u0) ERR_INVALID_AMOUNT)
    
    (map-set governance-proposals
      { proposal-id: proposal-id }
      {
        proposer: tx-sender,
        title: title,
        description: description,
        proposal-type: proposal-type,
        amount-requested: amount-requested,
        creation-block: current-block,
        voting-end-block: (+ current-block PROPOSAL_VOTING_PERIOD),
        votes-for: u0,
        votes-against: u0,
        status: STATUS_PENDING,
        executed: false
      }
    )
    
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)
  )
)

;; Vote on governance proposal
(define-public (vote-on-proposal (proposal-id uint) (support bool))
  (let
    (
      (proposal-data (unwrap! (map-get? governance-proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
      (existing-vote (map-get? proposal-votes { proposal-id: proposal-id, voter: tx-sender }))
    )
    (asserts! (is-none existing-vote) ERR_ALREADY_VOTED)
    (asserts! (<= stacks-block-height (get voting-end-block proposal-data)) ERR_VOTING_ENDED)
    (asserts! (is-eligible-voter tx-sender) ERR_WORKER_NOT_ELIGIBLE)
    
    ;; Record vote
    (map-set proposal-votes
      { proposal-id: proposal-id, voter: tx-sender }
      { vote: support, vote-block: stacks-block-height }
    )
    
    ;; Update vote counts
    (if support
      (map-set governance-proposals
        { proposal-id: proposal-id }
        (merge proposal-data { votes-for: (+ (get votes-for proposal-data) u1) })
      )
      (map-set governance-proposals
        { proposal-id: proposal-id }
        (merge proposal-data { votes-against: (+ (get votes-against proposal-data) u1) })
      )
    )
    
    (ok true)
  )
)

;; Emergency pause (admin only)
(define-public (pause-pool (pause bool))
  (begin
    (asserts! (is-admin-or-owner tx-sender) ERR_NOT_AUTHORIZED)
    (var-set pool-paused pause)
    (ok pause)
  )
)

;; Add admin (owner only)
(define-public (add-admin (admin-address principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set admins { admin-address: admin-address } { is-admin: true })
    (ok true)
  )
)

;; read only functions

;; Get total pool balance
(define-read-only (get-total-pool-balance)
  (var-get total-pool-balance)
)

;; Get benefit claim information
(define-read-only (get-claim-info (claim-id uint))
  (map-get? benefit-claims { claim-id: claim-id })
)

;; Get worker contribution history
(define-read-only (get-worker-contributions (worker-address principal))
  (map-get? worker-contributions { worker-address: worker-address })
)

;; Get governance proposal
(define-read-only (get-proposal-info (proposal-id uint))
  (map-get? governance-proposals { proposal-id: proposal-id })
)

;; Get benefit pool balance for specific type
(define-read-only (get-benefit-pool-balance (benefit-type (string-ascii 32)))
  (if (is-eq benefit-type BENEFIT_HEALTHCARE)
    (var-get healthcare-pool)
    (if (is-eq benefit-type BENEFIT_UNEMPLOYMENT)
      (var-get unemployment-pool)
      (if (is-eq benefit-type BENEFIT_EMERGENCY)
        (var-get emergency-pool)
        (if (is-eq benefit-type BENEFIT_TRAINING)
          (var-get training-pool)
          u0
        )
      )
    )
  )
)

;; Get pool statistics
(define-read-only (get-pool-stats (stat-key (string-ascii 32)))
  (map-get? pool-stats { stat-key: stat-key })
)

;; Check if pool is paused
(define-read-only (is-pool-paused)
  (var-get pool-paused)
)

;; private functions

;; Check if benefit type is valid
(define-private (is-valid-benefit-type (benefit-type (string-ascii 32)))
  (or
    (is-eq benefit-type BENEFIT_HEALTHCARE)
    (or
      (is-eq benefit-type BENEFIT_UNEMPLOYMENT)
      (or
        (is-eq benefit-type BENEFIT_EMERGENCY)
        (is-eq benefit-type BENEFIT_TRAINING)
      )
    )
  )
)

;; Update benefit pool balance
(define-private (update-benefit-pool-balance (benefit-type (string-ascii 32)) (new-balance uint))
  (if (is-eq benefit-type BENEFIT_HEALTHCARE)
    (var-set healthcare-pool new-balance)
    (if (is-eq benefit-type BENEFIT_UNEMPLOYMENT)
      (var-set unemployment-pool new-balance)
      (if (is-eq benefit-type BENEFIT_EMERGENCY)
        (var-set emergency-pool new-balance)
        (if (is-eq benefit-type BENEFIT_TRAINING)
          (var-set training-pool new-balance)
          false
        )
      )
    )
  )
)

;; Check if worker is eligible (simplified - in real implementation would call worker-registry)
(define-private (is-eligible-worker (worker-address principal))
  ;; This would call the worker-registry contract to check eligibility
  ;; For now, we'll return true as a placeholder
  true
)

;; Check if address can vote (simplified)
(define-private (is-eligible-voter (voter-address principal))
  ;; This would call the worker-registry contract to check voting eligibility
  ;; For now, we'll return true as a placeholder
  true
)

;; Check if caller is admin or contract owner
(define-private (is-admin-or-owner (caller principal))
  (or
    (is-eq caller CONTRACT_OWNER)
    (default-to false (get is-admin (map-get? admins { admin-address: caller })))
  )
)

