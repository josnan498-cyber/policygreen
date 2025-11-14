;; PolicyGreen - Climate Policy DAO
;; A decentralized autonomous organization for community-driven emission policies

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-not-member (err u101))
(define-constant err-already-member (err u102))
(define-constant err-policy-not-found (err u103))
(define-constant err-voting-ended (err u104))
(define-constant err-voting-active (err u105))
(define-constant err-already-voted (err u106))
(define-constant err-policy-not-approved (err u107))
(define-constant err-policy-already-executed (err u108))
(define-constant err-insufficient-reputation (err u109))
(define-constant err-invalid-amount (err u110))
(define-constant err-policy-not-active (err u111))
(define-constant err-insufficient-funds (err u112))

;; Governance parameters
(define-constant voting-period u1440) ;; ~10 days in blocks
(define-constant quorum-percentage u30)
(define-constant approval-threshold u60)
(define-constant min-reputation-to-propose u10)
(define-constant initial-reputation u1)

;; Policy categories
(define-constant category-carbon-reduction u1)
(define-constant category-renewable-energy u2)
(define-constant category-waste-management u3)
(define-constant category-conservation u4)
(define-constant category-education u5)
(define-constant category-transportation u6)

;; Policy status
(define-constant status-pending u0)
(define-constant status-active u1)
(define-constant status-approved u2)
(define-constant status-rejected u3)
(define-constant status-executed u4)
(define-constant status-completed u5)
(define-constant status-cancelled u6)

;; Data Variables
(define-data-var policy-counter uint u0)
(define-data-var total-members uint u0)
(define-data-var total-reputation uint u0)
(define-data-var treasury-balance uint u0)

;; Data Maps

;; Member information
(define-map members
  principal
  {
    reputation: uint,
    joined-at: uint,
    policies-created: uint,
    votes-cast: uint
  }
)

;; Policy proposals
(define-map policies
  uint
  {
    creator: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    category: uint,
    emission-target: uint,
    funding-required: uint,
    created-at: uint,
    voting-ends-at: uint,
    status: uint,
    votes-for: uint,
    votes-against: uint,
    total-voting-power: uint,
    executed-at: uint,
    emission-impact: uint
  }
)

;; Vote tracking
(define-map votes
  { policy-id: uint, voter: principal }
  { vote: bool, voting-power: uint, voted-at: uint }
)

;; Policy funding
(define-map policy-funds
  uint
  { allocated: uint, spent: uint, contributed: uint }
)

;; Member contributions to policies
(define-map member-contributions
  { policy-id: uint, contributor: principal }
  uint
)

;; Read-only functions

(define-read-only (is-member (account principal))
  (is-some (map-get? members account))
)

(define-read-only (get-member-info (account principal))
  (ok (map-get? members account))
)

(define-read-only (get-policy-details (policy-id uint))
  (ok (map-get? policies policy-id))
)

(define-read-only (get-vote-info (policy-id uint) (voter principal))
  (ok (map-get? votes { policy-id: policy-id, voter: voter }))
)

(define-read-only (get-policy-funding (policy-id uint))
  (ok (map-get? policy-funds policy-id))
)

(define-read-only (get-member-contribution (policy-id uint) (contributor principal))
  (ok (default-to u0 (map-get? member-contributions { policy-id: policy-id, contributor: contributor })))
)

(define-read-only (get-total-members)
  (ok (var-get total-members))
)

(define-read-only (get-total-reputation)
  (ok (var-get total-reputation))
)

(define-read-only (get-treasury-balance)
  (ok (var-get treasury-balance))
)

(define-read-only (get-policy-count)
  (ok (var-get policy-counter))
)

(define-read-only (has-voted (policy-id uint) (voter principal))
  (is-some (map-get? votes { policy-id: policy-id, voter: voter }))
)

(define-read-only (calculate-quorum (total-voting-power uint))
  (let
    (
      (total-rep (var-get total-reputation))
      (required-votes (/ (* total-rep quorum-percentage) u100))
    )
    (>= total-voting-power required-votes)
  )
)

(define-read-only (is-policy-approved (policy-id uint))
  (match (map-get? policies policy-id)
    policy
    (let
      (
        (total-votes (+ (get votes-for policy) (get votes-against policy)))
        (approval-votes (/ (* total-votes approval-threshold) u100))
      )
      (and
        (>= (get votes-for policy) approval-votes)
        (calculate-quorum (get total-voting-power policy))
      )
    )
    false
  )
)

;; Public functions

;; Register as a member
(define-public (register-member)
  (let
    (
      (caller tx-sender)
      (current-block stacks-block-height)
    )
    (asserts! (not (is-member caller)) err-already-member)
    (map-set members caller
      {
        reputation: initial-reputation,
        joined-at: current-block,
        policies-created: u0,
        votes-cast: u0
      }
    )
    (var-set total-members (+ (var-get total-members) u1))
    (var-set total-reputation (+ (var-get total-reputation) initial-reputation))
    (ok true)
  )
)

;; Create a new policy proposal
(define-public (create-policy-proposal
  (title (string-ascii 100))
  (description (string-ascii 500))
  (category uint)
  (emission-target uint)
  (funding-required uint)
)
  (let
    (
      (caller tx-sender)
      (current-block stacks-block-height)
      (new-policy-id (+ (var-get policy-counter) u1))
      (member-data (unwrap! (map-get? members caller) err-not-member))
    )
    (asserts! (>= (get reputation member-data) min-reputation-to-propose) err-insufficient-reputation)
    (asserts! (and (>= category u1) (<= category u6)) err-not-authorized)
    
    (map-set policies new-policy-id
      {
        creator: caller,
        title: title,
        description: description,
        category: category,
        emission-target: emission-target,
        funding-required: funding-required,
        created-at: current-block,
        voting-ends-at: (+ current-block voting-period),
        status: status-active,
        votes-for: u0,
        votes-against: u0,
        total-voting-power: u0,
        executed-at: u0,
        emission-impact: u0
      }
    )
    
    (map-set policy-funds new-policy-id
      { allocated: u0, spent: u0, contributed: u0 }
    )
    
    (map-set members caller
      (merge member-data { policies-created: (+ (get policies-created member-data) u1) })
    )
    
    (var-set policy-counter new-policy-id)
    (ok new-policy-id)
  )
)

;; Vote on a policy
(define-public (vote-on-policy (policy-id uint) (vote-for bool))
  (let
    (
      (caller tx-sender)
      (current-block stacks-block-height)
      (policy (unwrap! (map-get? policies policy-id) err-policy-not-found))
      (member-data (unwrap! (map-get? members caller) err-not-member))
      (voting-power (get reputation member-data))
    )
    (asserts! (not (has-voted policy-id caller)) err-already-voted)
    (asserts! (<= current-block (get voting-ends-at policy)) err-voting-ended)
    (asserts! (is-eq (get status policy) status-active) err-policy-not-active)
    
    (map-set votes
      { policy-id: policy-id, voter: caller }
      { vote: vote-for, voting-power: voting-power, voted-at: current-block }
    )
    
    (map-set policies policy-id
      (merge policy
        {
          votes-for: (if vote-for (+ (get votes-for policy) voting-power) (get votes-for policy)),
          votes-against: (if vote-for (get votes-against policy) (+ (get votes-against policy) voting-power)),
          total-voting-power: (+ (get total-voting-power policy) voting-power)
        }
      )
    )
    
    (map-set members caller
      (merge member-data { votes-cast: (+ (get votes-cast member-data) u1) })
    )
    
    (ok true)
  )
)

;; Execute an approved policy
(define-public (execute-policy (policy-id uint))
  (let
    (
      (current-block stacks-block-height)
      (policy (unwrap! (map-get? policies policy-id) err-policy-not-found))
    )
    (asserts! (> current-block (get voting-ends-at policy)) err-voting-active)
    (asserts! (is-eq (get status policy) status-active) err-policy-already-executed)
    (asserts! (is-policy-approved policy-id) err-policy-not-approved)
    
    (map-set policies policy-id
      (merge policy
        {
          status: status-executed,
          executed-at: current-block
        }
      )
    )
    
    (ok true)
  )
)

;; Cancel a policy (only creator, before voting ends)
(define-public (cancel-policy (policy-id uint))
  (let
    (
      (caller tx-sender)
      (current-block stacks-block-height)
      (policy (unwrap! (map-get? policies policy-id) err-policy-not-found))
    )
    (asserts! (is-eq caller (get creator policy)) err-not-authorized)
    (asserts! (<= current-block (get voting-ends-at policy)) err-voting-ended)
    
    (map-set policies policy-id
      (merge policy { status: status-cancelled })
    )
    
    (ok true)
  )
)

;; Update policy status during implementation
(define-public (update-policy-status (policy-id uint) (new-status uint))
  (let
    (
      (caller tx-sender)
      (policy (unwrap! (map-get? policies policy-id) err-policy-not-found))
    )
    (asserts! (or (is-eq caller (get creator policy)) (is-eq caller contract-owner)) err-not-authorized)
    (asserts! (is-eq (get status policy) status-executed) err-policy-not-active)
    
    (map-set policies policy-id
      (merge policy { status: new-status })
    )
    
    (ok true)
  )
)

;; Record emission impact
(define-public (record-emission-impact (policy-id uint) (impact uint))
  (let
    (
      (caller tx-sender)
      (policy (unwrap! (map-get? policies policy-id) err-policy-not-found))
    )
    (asserts! (or (is-eq caller (get creator policy)) (is-eq caller contract-owner)) err-not-authorized)
    
    (map-set policies policy-id
      (merge policy { emission-impact: (+ (get emission-impact policy) impact) })
    )
    
    (ok true)
  )
)

;; Complete a policy
(define-public (complete-policy (policy-id uint))
  (let
    (
      (caller tx-sender)
      (policy (unwrap! (map-get? policies policy-id) err-policy-not-found))
    )
    (asserts! (or (is-eq caller (get creator policy)) (is-eq caller contract-owner)) err-not-authorized)
    (asserts! (is-eq (get status policy) status-executed) err-policy-not-active)
    
    (map-set policies policy-id
      (merge policy { status: status-completed })
    )
    
    (ok true)
  )
)

;; Update member reputation (governance-controlled)
(define-public (update-reputation (member principal) (new-reputation uint))
  (let
    (
      (caller tx-sender)
      (member-data (unwrap! (map-get? members member) err-not-member))
      (old-reputation (get reputation member-data))
    )
    (asserts! (is-eq caller contract-owner) err-not-authorized)
    
    (map-set members member
      (merge member-data { reputation: new-reputation })
    )
    
    (var-set total-reputation (+ (- (var-get total-reputation) old-reputation) new-reputation))
    (ok true)
  )
)

;; Fund a policy from treasury
(define-public (fund-policy (policy-id uint) (amount uint))
  (let
    (
      (caller tx-sender)
      (policy (unwrap! (map-get? policies policy-id) err-policy-not-found))
      (funding (unwrap! (map-get? policy-funds policy-id) err-policy-not-found))
      (current-treasury (var-get treasury-balance))
    )
    (asserts! (is-eq caller contract-owner) err-not-authorized)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= current-treasury amount) err-insufficient-funds)
    (asserts! (is-eq (get status policy) status-executed) err-policy-not-active)
    
    (map-set policy-funds policy-id
      (merge funding { allocated: (+ (get allocated funding) amount) })
    )
    
    (var-set treasury-balance (- current-treasury amount))
    (ok true)
  )
)

;; Member contribution to policy
(define-public (contribute-to-policy (policy-id uint) (amount uint))
  (let
    (
      (caller tx-sender)
      (policy (unwrap! (map-get? policies policy-id) err-policy-not-found))
      (funding (unwrap! (map-get? policy-funds policy-id) err-policy-not-found))
      (current-contribution (default-to u0 (map-get? member-contributions { policy-id: policy-id, contributor: caller })))
    )
    (asserts! (is-member caller) err-not-member)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (is-eq (get status policy) status-executed) err-policy-not-active)
    
    (map-set policy-funds policy-id
      (merge funding { contributed: (+ (get contributed funding) amount) })
    )
    
    (map-set member-contributions
      { policy-id: policy-id, contributor: caller }
      (+ current-contribution amount)
    )
    
    (ok true)
  )
)

;; Record policy spending
(define-public (record-spending (policy-id uint) (amount uint))
  (let
    (
      (caller tx-sender)
      (policy (unwrap! (map-get? policies policy-id) err-policy-not-found))
      (funding (unwrap! (map-get? policy-funds policy-id) err-policy-not-found))
    )
    (asserts! (or (is-eq caller (get creator policy)) (is-eq caller contract-owner)) err-not-authorized)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= (get allocated funding) (+ (get spent funding) amount)) err-insufficient-funds)
    
    (map-set policy-funds policy-id
      (merge funding { spent: (+ (get spent funding) amount) })
    )
    
    (ok true)
  )
)

;; Add funds to treasury (for testing/governance)
(define-public (add-to-treasury (amount uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-eq caller contract-owner) err-not-authorized)
    (asserts! (> amount u0) err-invalid-amount)
    
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok true)
  )
)

;; title: policygreen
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

