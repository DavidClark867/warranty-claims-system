;; Warranty Registry Contract
;; Manages product warranties from registration to expiration

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-warranty-not-found (err u101))
(define-constant err-warranty-expired (err u102))
(define-constant err-invalid-duration (err u103))
(define-constant err-already-registered (err u104))
(define-constant err-invalid-transfer (err u105))
(define-constant err-warranty-exists (err u106))

;; Data Variables
(define-data-var warranty-id-nonce uint u0)
(define-data-var manufacturer-nonce uint u0)

;; Data Maps
(define-map warranties
  { warranty-id: uint }
  {
    owner: principal,
    product-id: (string-ascii 64),
    manufacturer: principal,
    purchase-date: uint,
    expiration-date: uint,
    coverage-type: (string-ascii 32),
    is-transferable: bool,
    is-active: bool,
    proof-hash: (buff 32)
  }
)

(define-map warranty-terms
  { warranty-id: uint }
  {
    coverage-duration: uint,
    covered-defects: (string-utf8 256),
    exclusions: (string-utf8 256),
    claim-procedure: (string-utf8 256)
  }
)

(define-map user-warranties
  { user: principal, index: uint }
  { warranty-id: uint }
)

(define-map user-warranty-count
  { user: principal }
  { count: uint }
)

(define-map manufacturers
  { manufacturer-id: uint }
  {
    address: principal,
    name: (string-ascii 64),
    is-verified: bool
  }
)

(define-map extended-warranties
  { warranty-id: uint }
  {
    original-expiration: uint,
    extended-expiration: uint,
    extension-cost: uint,
    extended-at: uint
  }
)

;; Private Functions
(define-private (is-warranty-owner (warranty-id uint) (user principal))
  (match (map-get? warranties { warranty-id: warranty-id })
    warranty (is-eq (get owner warranty) user)
    false
  )
)

(define-private (is-warranty-active (warranty-id uint))
  (match (map-get? warranties { warranty-id: warranty-id })
    warranty (and 
      (get is-active warranty)
      (> (get expiration-date warranty) stacks-block-height)
    )
    false
  )
)

;; Public Functions

;; Register a new warranty
(define-public (register-warranty 
    (product-id (string-ascii 64))
    (manufacturer principal)
    (coverage-duration uint)
    (coverage-type (string-ascii 32))
    (is-transferable bool)
    (proof-hash (buff 32))
    (covered-defects (string-utf8 256))
    (exclusions (string-utf8 256))
    (claim-procedure (string-utf8 256))
  )
  (let
    (
      (new-id (+ (var-get warranty-id-nonce) u1))
      (expiration (+ stacks-block-height coverage-duration))
      (user-count (default-to { count: u0 } (map-get? user-warranty-count { user: tx-sender })))
    )
    (asserts! (> coverage-duration u0) err-invalid-duration)
    
    (map-set warranties
      { warranty-id: new-id }
      {
        owner: tx-sender,
        product-id: product-id,
        manufacturer: manufacturer,
        purchase-date: stacks-block-height,
        expiration-date: expiration,
        coverage-type: coverage-type,
        is-transferable: is-transferable,
        is-active: true,
        proof-hash: proof-hash
      }
    )
    
    (map-set warranty-terms
      { warranty-id: new-id }
      {
        coverage-duration: coverage-duration,
        covered-defects: covered-defects,
        exclusions: exclusions,
        claim-procedure: claim-procedure
      }
    )
    
    (map-set user-warranties
      { user: tx-sender, index: (get count user-count) }
      { warranty-id: new-id }
    )
    
    (map-set user-warranty-count
      { user: tx-sender }
      { count: (+ (get count user-count) u1) }
    )
    
    (var-set warranty-id-nonce new-id)
    (ok new-id)
  )
)

;; Transfer warranty to new owner
(define-public (transfer-warranty (warranty-id uint) (new-owner principal))
  (let
    (
      (warranty (unwrap! (map-get? warranties { warranty-id: warranty-id }) err-warranty-not-found))
      (new-owner-count (default-to { count: u0 } (map-get? user-warranty-count { user: new-owner })))
    )
    (asserts! (is-warranty-owner warranty-id tx-sender) err-not-authorized)
    (asserts! (get is-transferable warranty) err-invalid-transfer)
    (asserts! (is-warranty-active warranty-id) err-warranty-expired)
    
    (map-set warranties
      { warranty-id: warranty-id }
      (merge warranty { owner: new-owner })
    )
    
    (map-set user-warranties
      { user: new-owner, index: (get count new-owner-count) }
      { warranty-id: warranty-id }
    )
    
    (map-set user-warranty-count
      { user: new-owner }
      { count: (+ (get count new-owner-count) u1) }
    )
    
    (ok true)
  )
)

;; Extend warranty coverage
(define-public (extend-warranty (warranty-id uint) (additional-duration uint))
  (let
    (
      (warranty (unwrap! (map-get? warranties { warranty-id: warranty-id }) err-warranty-not-found))
      (original-expiration (get expiration-date warranty))
      (new-expiration (+ original-expiration additional-duration))
    )
    (asserts! (is-warranty-owner warranty-id tx-sender) err-not-authorized)
    (asserts! (> additional-duration u0) err-invalid-duration)
    
    (map-set warranties
      { warranty-id: warranty-id }
      (merge warranty { expiration-date: new-expiration })
    )
    
    (map-set extended-warranties
      { warranty-id: warranty-id }
      {
        original-expiration: original-expiration,
        extended-expiration: new-expiration,
        extension-cost: u0,
        extended-at: stacks-block-height
      }
    )
    
    (ok new-expiration)
  )
)

;; Deactivate warranty
(define-public (deactivate-warranty (warranty-id uint))
  (let
    (
      (warranty (unwrap! (map-get? warranties { warranty-id: warranty-id }) err-warranty-not-found))
    )
    (asserts! (is-warranty-owner warranty-id tx-sender) err-not-authorized)
    
    (map-set warranties
      { warranty-id: warranty-id }
      (merge warranty { is-active: false })
    )
    
    (ok true)
  )
)

;; Register manufacturer
(define-public (register-manufacturer (name (string-ascii 64)))
  (let
    (
      (new-id (+ (var-get manufacturer-nonce) u1))
    )
    (map-set manufacturers
      { manufacturer-id: new-id }
      {
        address: tx-sender,
        name: name,
        is-verified: false
      }
    )
    
    (var-set manufacturer-nonce new-id)
    (ok new-id)
  )
)

;; Read-only Functions

;; Get warranty details
(define-read-only (get-warranty (warranty-id uint))
  (map-get? warranties { warranty-id: warranty-id })
)

;; Get warranty terms
(define-read-only (get-warranty-terms (warranty-id uint))
  (map-get? warranty-terms { warranty-id: warranty-id })
)

;; Get user warranty count
(define-read-only (get-user-warranty-count (user principal))
  (default-to { count: u0 } (map-get? user-warranty-count { user: user }))
)

;; Get user warranty by index
(define-read-only (get-user-warranty-by-index (user principal) (index uint))
  (map-get? user-warranties { user: user, index: index })
)

;; Check if warranty is valid
(define-read-only (is-warranty-valid (warranty-id uint))
  (is-warranty-active warranty-id)
)

;; Get manufacturer info
(define-read-only (get-manufacturer (manufacturer-id uint))
  (map-get? manufacturers { manufacturer-id: manufacturer-id })
)

;; Get extended warranty info
(define-read-only (get-extended-warranty (warranty-id uint))
  (map-get? extended-warranties { warranty-id: warranty-id })
)

;; Get current warranty ID nonce
(define-read-only (get-warranty-nonce)
  (var-get warranty-id-nonce)
)

;; title: warranty-registry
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

