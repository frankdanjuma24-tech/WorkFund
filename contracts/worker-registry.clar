;; title: worker-registry
;; version: 1.0.0
;; summary: Worker registration and management system for WorkFund benefits pool
;; description: Manages worker profiles, verification status, contribution history, and eligibility tracking

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_WORKER_EXISTS (err u101))
(define-constant ERR_WORKER_NOT_FOUND (err u102))
(define-constant ERR_INVALID_STATUS (err u103))
(define-constant ERR_NOT_VERIFIED (err u104))
(define-constant ERR_INSUFFICIENT_CONTRIBUTIONS (err u105))
(define-constant ERR_INVALID_AMOUNT (err u106))
(define-constant ERR_COOLDOWN_PERIOD (err u107))

;; Worker status constants
(define-constant STATUS_PENDING u0)
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_INACTIVE u2)
(define-constant STATUS_SUSPENDED u3)

;; Minimum contribution period (90 days in blocks)
(define-constant MIN_CONTRIBUTION_PERIOD u12960) ;; ~90 days assuming 10min blocks
(define-constant MIN_CONTRIBUTIONS u5) ;; Minimum number of contributions

;; data vars
(define-data-var total-workers uint u0)
(define-data-var next-worker-id uint u1)

;; data maps
(define-map workers
  { worker-address: principal }
  {
    worker-id: uint,
    name: (string-ascii 64),
    email: (string-ascii 128),
    status: uint,
    registration-block: uint,
    verification-block: (optional uint),
    total-contributions: uint,
    contribution-count: uint,
    last-contribution-block: uint,
    benefit-claims-count: uint,
    reputation-score: uint,
    is-admin: bool
  }
)

(define-map worker-by-id
  { worker-id: uint }
  { worker-address: principal }
)

(define-map contribution-history
  { worker-address: principal, contribution-id: uint }
  {
    amount: uint,
    block-height: uint,
    contribution-type: (string-ascii 32)
  }
)

(define-map worker-contributions-count
  { worker-address: principal }
  { count: uint }
)

(define-map benefit-usage
  { worker-address: principal, claim-id: uint }
  {
    benefit-type: (string-ascii 32),
    amount: uint,
    claim-block: uint,
    status: (string-ascii 16)
  }
)

(define-map worker-benefit-claims-count
  { worker-address: principal }
  { count: uint }
)

;; Admin management
(define-map admins
  { admin-address: principal }
  { is-admin: bool }
)

;; public functions

;; Initialize contract with owner as admin
(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set admins { admin-address: CONTRACT_OWNER } { is-admin: true })
    (ok true)
  )
)

;; Register a new worker
(define-public (register-worker (name (string-ascii 64)) (email (string-ascii 128)))
  (let
    (
      (worker-id (var-get next-worker-id))
      (current-block stacks-block-height)
    )
    (asserts! (is-none (map-get? workers { worker-address: tx-sender })) ERR_WORKER_EXISTS)
    (asserts! (> (len name) u0) ERR_INVALID_AMOUNT)
    (asserts! (> (len email) u0) ERR_INVALID_AMOUNT)
    
    ;; Create worker record
    (map-set workers
      { worker-address: tx-sender }
      {
        worker-id: worker-id,
        name: name,
        email: email,
        status: STATUS_PENDING,
        registration-block: current-block,
        verification-block: none,
        total-contributions: u0,
        contribution-count: u0,
        last-contribution-block: u0,
        benefit-claims-count: u0,
        reputation-score: u100, ;; Start with base score
        is-admin: false
      }
    )
    
    ;; Create reverse lookup
    (map-set worker-by-id
      { worker-id: worker-id }
      { worker-address: tx-sender }
    )
    
    ;; Initialize counters
    (map-set worker-contributions-count
      { worker-address: tx-sender }
      { count: u0 }
    )
    
    (map-set worker-benefit-claims-count
      { worker-address: tx-sender }
      { count: u0 }
    )
    
    ;; Update global counters
    (var-set total-workers (+ (var-get total-workers) u1))
    (var-set next-worker-id (+ worker-id u1))
    
    (ok worker-id)
  )
)

;; Verify a worker (admin only)
(define-public (verify-worker (worker-address principal))
  (let
    (
      (worker-data (unwrap! (map-get? workers { worker-address: worker-address }) ERR_WORKER_NOT_FOUND))
      (current-block stacks-block-height)
    )
    (asserts! (is-admin-or-owner tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status worker-data) STATUS_PENDING) ERR_INVALID_STATUS)
    
    (map-set workers
      { worker-address: worker-address }
      (merge worker-data {
        status: STATUS_ACTIVE,
        verification-block: (some current-block)
      })
    )
    
    (ok true)
  )
)

;; Update worker status (admin only)
(define-public (update-worker-status (worker-address principal) (new-status uint))
  (let
    (
      (worker-data (unwrap! (map-get? workers { worker-address: worker-address }) ERR_WORKER_NOT_FOUND))
    )
    (asserts! (is-admin-or-owner tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (<= new-status STATUS_SUSPENDED) ERR_INVALID_STATUS)
    
    (map-set workers
      { worker-address: worker-address }
      (merge worker-data { status: new-status })
    )
    
    (ok true)
  )
)

;; Record a contribution
(define-public (record-contribution (worker-address principal) (amount uint) (contribution-type (string-ascii 32)))
  (let
    (
      (worker-data (unwrap! (map-get? workers { worker-address: worker-address }) ERR_WORKER_NOT_FOUND))
      (contribution-count-data (default-to { count: u0 } (map-get? worker-contributions-count { worker-address: worker-address })))
      (current-block stacks-block-height)
      (new-contribution-id (+ (get count contribution-count-data) u1))
    )
    (asserts! (is-admin-or-owner tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (is-eq (get status worker-data) STATUS_ACTIVE) ERR_NOT_VERIFIED)
    
    ;; Record the contribution
    (map-set contribution-history
      { worker-address: worker-address, contribution-id: new-contribution-id }
      {
        amount: amount,
        block-height: current-block,
        contribution-type: contribution-type
      }
    )
    
    ;; Update contribution count
    (map-set worker-contributions-count
      { worker-address: worker-address }
      { count: new-contribution-id }
    )
    
    ;; Update worker data
    (map-set workers
      { worker-address: worker-address }
      (merge worker-data {
        total-contributions: (+ (get total-contributions worker-data) amount),
        contribution-count: new-contribution-id,
        last-contribution-block: current-block,
        reputation-score: (+ (get reputation-score worker-data) u1)
      })
    )
    
    (ok new-contribution-id)
  )
)

;; Record a benefit claim
(define-public (record-benefit-claim (worker-address principal) (benefit-type (string-ascii 32)) (amount uint))
  (let
    (
      (worker-data (unwrap! (map-get? workers { worker-address: worker-address }) ERR_WORKER_NOT_FOUND))
      (claim-count-data (default-to { count: u0 } (map-get? worker-benefit-claims-count { worker-address: worker-address })))
      (current-block stacks-block-height)
      (new-claim-id (+ (get count claim-count-data) u1))
    )
    (asserts! (is-admin-or-owner tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (is-eq (get status worker-data) STATUS_ACTIVE) ERR_NOT_VERIFIED)
    
    ;; Record the benefit claim
    (map-set benefit-usage
      { worker-address: worker-address, claim-id: new-claim-id }
      {
        benefit-type: benefit-type,
        amount: amount,
        claim-block: current-block,
        status: "approved"
      }
    )
    
    ;; Update claim count
    (map-set worker-benefit-claims-count
      { worker-address: worker-address }
      { count: new-claim-id }
    )
    
    ;; Update worker data
    (map-set workers
      { worker-address: worker-address }
      (merge worker-data {
        benefit-claims-count: new-claim-id
      })
    )
    
    (ok new-claim-id)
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

;; Remove admin (owner only)
(define-public (remove-admin (admin-address principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (not (is-eq admin-address CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    (map-delete admins { admin-address: admin-address })
    (ok true)
  )
)

;; read only functions

;; Get worker information
(define-read-only (get-worker-info (worker-address principal))
  (map-get? workers { worker-address: worker-address })
)

;; Get worker by ID
(define-read-only (get-worker-by-id (worker-id uint))
  (match (map-get? worker-by-id { worker-id: worker-id })
    worker-lookup (map-get? workers { worker-address: (get worker-address worker-lookup) })
    none
  )
)

;; Check if worker is eligible for benefits
(define-read-only (is-eligible-for-benefits (worker-address principal))
  (match (map-get? workers { worker-address: worker-address })
    worker-data
    (let
      (
        (contribution-period (- stacks-block-height (get registration-block worker-data)))
        (is-active (is-eq (get status worker-data) STATUS_ACTIVE))
        (has-min-period (>= contribution-period MIN_CONTRIBUTION_PERIOD))
        (has-min-contributions (>= (get contribution-count worker-data) MIN_CONTRIBUTIONS))
      )
      (and is-active has-min-period has-min-contributions)
    )
    false
  )
)

;; Get contribution history
(define-read-only (get-contribution (worker-address principal) (contribution-id uint))
  (map-get? contribution-history { worker-address: worker-address, contribution-id: contribution-id })
)

;; Get benefit claim
(define-read-only (get-benefit-claim (worker-address principal) (claim-id uint))
  (map-get? benefit-usage { worker-address: worker-address, claim-id: claim-id })
)

;; Get total workers count
(define-read-only (get-total-workers)
  (var-get total-workers)
)

;; Check if address is admin
(define-read-only (is-admin (address principal))
  (default-to false (get is-admin (map-get? admins { admin-address: address })))
)

;; Get contribution count for worker
(define-read-only (get-worker-contribution-count (worker-address principal))
  (default-to { count: u0 } (map-get? worker-contributions-count { worker-address: worker-address }))
)

;; Get benefit claims count for worker
(define-read-only (get-worker-benefit-claims-count (worker-address principal))
  (default-to { count: u0 } (map-get? worker-benefit-claims-count { worker-address: worker-address }))
)

;; Check worker status
(define-read-only (get-worker-status (worker-address principal))
  (match (map-get? workers { worker-address: worker-address })
    worker-data (some (get status worker-data))
    none
  )
)

;; private functions

;; Check if caller is admin or contract owner
(define-private (is-admin-or-owner (caller principal))
  (or
    (is-eq caller CONTRACT_OWNER)
    (default-to false (get is-admin (map-get? admins { admin-address: caller })))
  )
)

