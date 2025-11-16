;; Tokenized Cooperative Thrift Contribution System
;; A decentralized platform for managing rotating savings and credit groups

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-invalid-params (err u105))
(define-constant err-group-full (err u106))
(define-constant err-group-not-active (err u107))
(define-constant err-already-contributed (err u108))
(define-constant err-cycle-not-complete (err u109))
(define-constant err-not-eligible (err u110))
(define-constant err-already-received-payout (err u111))
(define-constant err-insufficient-balance (err u112))
(define-constant err-transfer-failed (err u113))
(define-constant err-group-not-started (err u114))
(define-constant err-deadline-passed (err u115))
(define-constant err-too-early (err u116))

;; Data Variables
(define-data-var group-counter uint u0)
(define-data-var next-group-id uint u1)

;; Data Maps

;; Group configuration and state
(define-map groups
  { group-id: uint }
  {
    coordinator: principal,
    contribution-amount: uint,
    cycle-duration: uint,
    max-members: uint,
    current-members: uint,
    current-cycle: uint,
    cycle-start-block: uint,
    is-active: bool,
    total-cycles: uint,
    pool-balance: uint,
    security-deposit: uint
  }
)

;; Member information per group
(define-map members
  { group-id: uint, member: principal }
  {
    join-block: uint,
    total-contributed: uint,
    missed-contributions: uint,
    has-received-payout: bool,
    payout-cycle: uint,
    is-active: bool,
    penalty-amount: uint,
    last-contribution-cycle: uint,
    security-paid: uint
  }
)

;; Cycle tracking
(define-map cycle-data
  { group-id: uint, cycle-number: uint }
  {
    start-block: uint,
    end-block: uint,
    contributions-collected: uint,
    total-amount: uint,
    payout-recipient: (optional principal),
    is-complete: bool,
    members-contributed: uint
  }
)

;; Contribution records
(define-map contributions
  { group-id: uint, cycle-number: uint, member: principal }
  {
    amount: uint,
    block-height: uint,
    on-time: bool
  }
)

;; Payout queue - tracks order of recipients
(define-map payout-queue
  { group-id: uint, position: uint }
  { recipient: principal }
)

;; Member position in queue
(define-map member-queue-position
  { group-id: uint, member: principal }
  { position: uint }
)

;; Read-only functions

(define-read-only (get-group-info (group-id uint))
  (map-get? groups { group-id: group-id })
)

(define-read-only (get-member-info (group-id uint) (member principal))
  (map-get? members { group-id: group-id, member: member })
)

(define-read-only (get-cycle-info (group-id uint) (cycle-number uint))
  (map-get? cycle-data { group-id: group-id, cycle-number: cycle-number })
)

(define-read-only (get-contribution-record (group-id uint) (cycle-number uint) (member principal))
  (map-get? contributions { group-id: group-id, cycle-number: cycle-number, member: member })
)

(define-read-only (get-current-cycle (group-id uint))
  (match (map-get? groups { group-id: group-id })
    group-info (ok (get current-cycle group-info))
    err-not-found
  )
)

(define-read-only (get-pool-balance (group-id uint))
  (match (map-get? groups { group-id: group-id })
    group-info (ok (get pool-balance group-info))
    err-not-found
  )
)

(define-read-only (get-payout-recipient (group-id uint) (position uint))
  (map-get? payout-queue { group-id: group-id, position: position })
)

(define-read-only (is-member-active (group-id uint) (member principal))
  (match (map-get? members { group-id: group-id, member: member })
    member-info (ok (get is-active member-info))
    (ok false)
  )
)

(define-read-only (has-contributed-this-cycle (group-id uint) (cycle-number uint) (member principal))
  (is-some (map-get? contributions { group-id: group-id, cycle-number: cycle-number, member: member }))
)

(define-read-only (calculate-penalty (missed-count uint) (contribution-amount uint))
  (ok (* missed-count (/ contribution-amount u10)))
)

;; Public functions

(define-public (initialize-group 
    (contribution-amount uint) 
    (cycle-duration uint) 
    (max-members uint)
    (security-deposit uint))
  (let
    (
      (group-id (var-get next-group-id))
    )
    (asserts! (> contribution-amount u0) err-invalid-amount)
    (asserts! (> cycle-duration u0) err-invalid-params)
    (asserts! (and (> max-members u1) (<= max-members u50)) err-invalid-params)
    (asserts! (>= security-deposit contribution-amount) err-invalid-params)
    
    (map-set groups
      { group-id: group-id }
      {
        coordinator: tx-sender,
        contribution-amount: contribution-amount,
        cycle-duration: cycle-duration,
        max-members: max-members,
        current-members: u0,
        current-cycle: u0,
        cycle-start-block: u0,
        is-active: false,
        total-cycles: u0,
        pool-balance: u0,
        security-deposit: security-deposit
      }
    )
    
    (var-set next-group-id (+ group-id u1))
    (ok group-id)
  )
)

(define-public (register-member (group-id uint))
  (let
    (
      (group (unwrap! (map-get? groups { group-id: group-id }) err-not-found))
      (security-amount (get security-deposit group))
    )
    (asserts! (is-none (map-get? members { group-id: group-id, member: tx-sender })) err-already-exists)
    (asserts! (< (get current-members group) (get max-members group)) err-group-full)
    
    ;; Transfer security deposit
    (unwrap! (stx-transfer? security-amount tx-sender (as-contract tx-sender)) err-transfer-failed)
    
    (let
      (
        (new-member-count (+ (get current-members group) u1))
        (queue-position new-member-count)
      )
      ;; Add member
      (map-set members
        { group-id: group-id, member: tx-sender }
        {
          join-block: stacks-block-height,
          total-contributed: u0,
          missed-contributions: u0,
          has-received-payout: false,
          payout-cycle: u0,
          is-active: true,
          penalty-amount: u0,
          last-contribution-cycle: u0,
          security-paid: security-amount
        }
      )
      
      ;; Add to payout queue
      (map-set payout-queue
        { group-id: group-id, position: queue-position }
        { recipient: tx-sender }
      )
      
      (map-set member-queue-position
        { group-id: group-id, member: tx-sender }
        { position: queue-position }
      )
      
      ;; Update group member count
      (map-set groups
        { group-id: group-id }
        (merge group { current-members: new-member-count })
      )
      
      (ok true)
    )
  )
)

(define-public (start-group (group-id uint))
  (let
    (
      (group (unwrap! (map-get? groups { group-id: group-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get coordinator group)) err-unauthorized)
    (asserts! (not (get is-active group)) err-already-exists)
    (asserts! (>= (get current-members group) u2) err-invalid-params)
    
    ;; Initialize first cycle
    (map-set cycle-data
      { group-id: group-id, cycle-number: u1 }
      {
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height (get cycle-duration group)),
        contributions-collected: u0,
        total-amount: u0,
        payout-recipient: (some (get recipient (unwrap! (map-get? payout-queue { group-id: group-id, position: u1 }) err-not-found))),
        is-complete: false,
        members-contributed: u0
      }
    )
    
    (map-set groups
      { group-id: group-id }
      (merge group { 
        is-active: true, 
        current-cycle: u1,
        cycle-start-block: stacks-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (make-contribution (group-id uint))
  (let
    (
      (group (unwrap! (map-get? groups { group-id: group-id }) err-not-found))
      (member-info (unwrap! (map-get? members { group-id: group-id, member: tx-sender }) err-not-found))
      (current-cycle (get current-cycle group))
      (cycle-info (unwrap! (map-get? cycle-data { group-id: group-id, cycle-number: current-cycle }) err-not-found))
      (contribution-amt (get contribution-amount group))
    )
    (asserts! (get is-active group) err-group-not-active)
    (asserts! (> current-cycle u0) err-group-not-started)
    (asserts! (get is-active member-info) err-not-eligible)
    (asserts! (not (has-contributed-this-cycle group-id current-cycle tx-sender)) err-already-contributed)
    (asserts! (<= stacks-block-height (get end-block cycle-info)) err-deadline-passed)
    
    ;; Transfer contribution
    (unwrap! (stx-transfer? contribution-amt tx-sender (as-contract tx-sender)) err-transfer-failed)
    
    (let
      (
        (on-time (< stacks-block-height (+ (get start-block cycle-info) (/ (get cycle-duration group) u2))))
        (new-total (+ (get total-amount cycle-info) contribution-amt))
        (new-members-contributed (+ (get members-contributed cycle-info) u1))
      )
      ;; Record contribution
      (map-set contributions
        { group-id: group-id, cycle-number: current-cycle, member: tx-sender }
        {
          amount: contribution-amt,
          block-height: stacks-block-height,
          on-time: on-time
        }
      )
      
      ;; Update member stats
      (map-set members
        { group-id: group-id, member: tx-sender }
        (merge member-info {
          total-contributed: (+ (get total-contributed member-info) contribution-amt),
          last-contribution-cycle: current-cycle
        })
      )
      
      ;; Update cycle data
      (map-set cycle-data
        { group-id: group-id, cycle-number: current-cycle }
        (merge cycle-info {
          contributions-collected: (+ (get contributions-collected cycle-info) u1),
          total-amount: new-total,
          members-contributed: new-members-contributed
        })
      )
      
      ;; Update group pool balance
      (map-set groups
        { group-id: group-id }
        (merge group { pool-balance: (+ (get pool-balance group) contribution-amt) })
      )
      
      (ok true)
    )
  )
)

(define-public (claim-payout (group-id uint))
  (let
    (
      (group (unwrap! (map-get? groups { group-id: group-id }) err-not-found))
      (member-info (unwrap! (map-get? members { group-id: group-id, member: tx-sender }) err-not-found))
      (current-cycle (get current-cycle group))
      (cycle-info (unwrap! (map-get? cycle-data { group-id: group-id, cycle-number: current-cycle }) err-not-found))
    )
    (asserts! (get is-active group) err-group-not-active)
    (asserts! (is-eq (some tx-sender) (get payout-recipient cycle-info)) err-unauthorized)
    (asserts! (not (get has-received-payout member-info)) err-already-received-payout)
    (asserts! (>= (get members-contributed cycle-info) (get current-members group)) err-cycle-not-complete)
    (asserts! (has-contributed-this-cycle group-id current-cycle tx-sender) err-not-eligible)
    
    (let
      (
        (payout-amount (get total-amount cycle-info))
      )
      (asserts! (>= (get pool-balance group) payout-amount) err-insufficient-balance)
      
      ;; Transfer payout
      (unwrap! (as-contract (stx-transfer? payout-amount tx-sender tx-sender)) err-transfer-failed)
      
      ;; Update member
      (map-set members
        { group-id: group-id, member: tx-sender }
        (merge member-info {
          has-received-payout: true,
          payout-cycle: current-cycle
        })
      )
      
      ;; Update cycle
      (map-set cycle-data
        { group-id: group-id, cycle-number: current-cycle }
        (merge cycle-info { is-complete: true })
      )
      
      ;; Update group balance
      (map-set groups
        { group-id: group-id }
        (merge group { pool-balance: (- (get pool-balance group) payout-amount) })
      )
      
      (ok payout-amount)
    )
  )
)

(define-public (rotate-cycle (group-id uint))
  (let
    (
      (group (unwrap! (map-get? groups { group-id: group-id }) err-not-found))
      (current-cycle (get current-cycle group))
      (cycle-info (unwrap! (map-get? cycle-data { group-id: group-id, cycle-number: current-cycle }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get coordinator group)) err-unauthorized)
    (asserts! (get is-active group) err-group-not-active)
    (asserts! (get is-complete cycle-info) err-cycle-not-complete)
    (asserts! (> stacks-block-height (get end-block cycle-info)) err-too-early)
    
    (let
      (
        (next-cycle (+ current-cycle u1))
        (next-position (+ (mod current-cycle (get current-members group)) u1))
        (next-recipient-data (map-get? payout-queue { group-id: group-id, position: next-position }))
      )
      ;; Check if all members have received payout (group complete)
      (if (<= next-cycle (get current-members group))
        (begin
          ;; Start next cycle
          (map-set cycle-data
            { group-id: group-id, cycle-number: next-cycle }
            {
              start-block: stacks-block-height,
              end-block: (+ stacks-block-height (get cycle-duration group)),
              contributions-collected: u0,
              total-amount: u0,
              payout-recipient: (if (is-some next-recipient-data)
                                  (some (get recipient (unwrap-panic next-recipient-data)))
                                  none),
              is-complete: false,
              members-contributed: u0
            }
          )
          
          (map-set groups
            { group-id: group-id }
            (merge group { 
              current-cycle: next-cycle,
              cycle-start-block: stacks-block-height,
              total-cycles: next-cycle
            })
          )
          
          (ok true)
        )
        ;; Group complete - deactivate
        (begin
          (map-set groups
            { group-id: group-id }
            (merge group { is-active: false })
          )
          (ok false)
        )
      )
    )
  )
)

(define-public (penalize-member (group-id uint) (member principal))
  (let
    (
      (group (unwrap! (map-get? groups { group-id: group-id }) err-not-found))
      (member-info (unwrap! (map-get? members { group-id: group-id, member: member }) err-not-found))
      (current-cycle (get current-cycle group))
    )
    (asserts! (is-eq tx-sender (get coordinator group)) err-unauthorized)
    (asserts! (get is-active group) err-group-not-active)
    (asserts! (not (has-contributed-this-cycle group-id current-cycle member)) err-invalid-params)
    
    (let
      (
        (new-missed (+ (get missed-contributions member-info) u1))
        (penalty (/ (get contribution-amount group) u10))
      )
      (map-set members
        { group-id: group-id, member: member }
        (merge member-info {
          missed-contributions: new-missed,
          penalty-amount: (+ (get penalty-amount member-info) penalty),
          is-active: (< new-missed u3)
        })
      )
      
      (ok true)
    )
  )
)

(define-public (withdraw-security (group-id uint))
  (let
    (
      (group (unwrap! (map-get? groups { group-id: group-id }) err-not-found))
      (member-info (unwrap! (map-get? members { group-id: group-id, member: tx-sender }) err-not-found))
    )
    (asserts! (not (get is-active group)) err-group-not-active)
    (asserts! (get has-received-payout member-info) err-not-eligible)
    (asserts! (< (get missed-contributions member-info) u3) err-not-eligible)
    
    (let
      (
        (refund-amount (- (get security-paid member-info) (get penalty-amount member-info)))
      )
      (asserts! (> refund-amount u0) err-insufficient-balance)
      
      (unwrap! (as-contract (stx-transfer? refund-amount tx-sender tx-sender)) err-transfer-failed)
      
      (map-set members
        { group-id: group-id, member: tx-sender }
        (merge member-info { security-paid: u0 })
      )
      
      (ok refund-amount)
    )
  )
)

;; title: thrift-pool
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

