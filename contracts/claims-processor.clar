;; Claims Processor Contract
;; Processes warranty claims from filing to resolution

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u200))
(define-constant err-claim-not-found (err u201))
(define-constant err-invalid-status (err u202))
(define-constant err-claim-already-resolved (err u203))
(define-constant err-invalid-claim (err u204))
(define-constant err-insufficient-evidence (err u205))

;; Claim Status Constants
(define-constant status-pending u0)
(define-constant status-under-review u1)
(define-constant status-approved u2)
(define-constant status-rejected u3)
(define-constant status-completed u4)

;; Resolution Type Constants
(define-constant resolution-repair u0)
(define-constant resolution-replacement u1)
(define-constant resolution-refund u2)
(define-constant resolution-store-credit u3)

;; Data Variables
(define-data-var claim-id-nonce uint u0)

;; Data Maps
(define-map claims
  { claim-id: uint }
  {
    claimant: principal,
    warranty-id: uint,
    manufacturer: principal,
    filed-at: uint,
    status: uint,
    defect-description: (string-utf8 512),
    resolution-type: (optional uint),
    resolved-at: (optional uint),
    estimated-resolution: uint
  }
)

(define-map claim-evidence
  { claim-id: uint, evidence-index: uint }
  {
    evidence-hash: (buff 32),
    evidence-type: (string-ascii 32),
    uploaded-at: uint
  }
)

(define-map claim-evidence-count
  { claim-id: uint }
  { count: uint }
)

(define-map claim-history
  { claim-id: uint, history-index: uint }
  {
    action: (string-ascii 64),
    actor: principal,
    timestamp: uint,
    notes: (string-utf8 256)
  }
)

(define-map claim-history-count
  { claim-id: uint }
  { count: uint }
)

(define-map user-claims
  { user: principal, index: uint }
  { claim-id: uint }
)

(define-map user-claim-count
  { user: principal }
  { count: uint }
)

(define-map claim-resolutions
  { claim-id: uint }
  {
    resolution-type: uint,
    refund-amount: uint,
    replacement-product: (string-ascii 64),
    service-provider: (optional principal),
    completion-date: uint
  }
)

(define-map manufacturer-claims
  { manufacturer: principal, index: uint }
  { claim-id: uint }
)

(define-map manufacturer-claim-count
  { manufacturer: principal }
  { count: uint }
)

;; Private Functions
(define-private (is-claim-owner (claim-id uint) (user principal))
  (match (map-get? claims { claim-id: claim-id })
    claim (is-eq (get claimant claim) user)
    false
  )
)

(define-private (is-claim-manufacturer (claim-id uint) (user principal))
  (match (map-get? claims { claim-id: claim-id })
    claim (is-eq (get manufacturer claim) user)
    false
  )
)

(define-private (is-claim-resolved (claim-id uint))
  (match (map-get? claims { claim-id: claim-id })
    claim (or 
      (is-eq (get status claim) status-approved)
      (is-eq (get status claim) status-rejected)
      (is-eq (get status claim) status-completed)
    )
    false
  )
)

(define-private (add-claim-history-entry
    (claim-id uint)
    (action (string-ascii 64))
    (notes (string-utf8 256))
  )
  (let
    (
      (history-count (default-to { count: u0 } (map-get? claim-history-count { claim-id: claim-id })))
      (new-index (get count history-count))
    )
    (map-set claim-history
      { claim-id: claim-id, history-index: new-index }
      {
        action: action,
        actor: tx-sender,
        timestamp: stacks-block-height,
        notes: notes
      }
    )
    (map-set claim-history-count
      { claim-id: claim-id }
      { count: (+ new-index u1) }
    )
    true
  )
)

;; Public Functions

;; File a new claim
(define-public (file-claim
    (warranty-id uint)
    (manufacturer principal)
    (defect-description (string-utf8 512))
    (estimated-resolution uint)
  )
  (let
    (
      (new-id (+ (var-get claim-id-nonce) u1))
      (user-count (default-to { count: u0 } (map-get? user-claim-count { user: tx-sender })))
      (mfg-count (default-to { count: u0 } (map-get? manufacturer-claim-count { manufacturer: manufacturer })))
    )
    (map-set claims
      { claim-id: new-id }
      {
        claimant: tx-sender,
        warranty-id: warranty-id,
        manufacturer: manufacturer,
        filed-at: stacks-block-height,
        status: status-pending,
        defect-description: defect-description,
        resolution-type: none,
        resolved-at: none,
        estimated-resolution: estimated-resolution
      }
    )
    
    (map-set user-claims
      { user: tx-sender, index: (get count user-count) }
      { claim-id: new-id }
    )
    
    (map-set user-claim-count
      { user: tx-sender }
      { count: (+ (get count user-count) u1) }
    )
    
    (map-set manufacturer-claims
      { manufacturer: manufacturer, index: (get count mfg-count) }
      { claim-id: new-id }
    )
    
    (map-set manufacturer-claim-count
      { manufacturer: manufacturer }
      { count: (+ (get count mfg-count) u1) }
    )
    
    (add-claim-history-entry new-id "claim-filed" u"Initial claim submission")
    
    (var-set claim-id-nonce new-id)
    (ok new-id)
  )
)

;; Upload evidence for claim
(define-public (upload-evidence
    (claim-id uint)
    (evidence-hash (buff 32))
    (evidence-type (string-ascii 32))
  )
  (let
    (
      (evidence-count (default-to { count: u0 } (map-get? claim-evidence-count { claim-id: claim-id })))
      (new-index (get count evidence-count))
    )
    (asserts! (is-claim-owner claim-id tx-sender) err-not-authorized)
    (asserts! (not (is-claim-resolved claim-id)) err-claim-already-resolved)
    
    (map-set claim-evidence
      { claim-id: claim-id, evidence-index: new-index }
      {
        evidence-hash: evidence-hash,
        evidence-type: evidence-type,
        uploaded-at: stacks-block-height
      }
    )
    
    (map-set claim-evidence-count
      { claim-id: claim-id }
      { count: (+ new-index u1) }
    )
    
    (add-claim-history-entry claim-id "evidence-uploaded" u"New evidence added to claim")
    
    (ok new-index)
  )
)

;; Update claim status
(define-public (update-claim-status (claim-id uint) (new-status uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-claim-not-found))
    )
    (asserts! (is-claim-manufacturer claim-id tx-sender) err-not-authorized)
    (asserts! (<= new-status status-completed) err-invalid-status)
    
    (map-set claims
      { claim-id: claim-id }
      (merge claim { status: new-status })
    )
    
    (add-claim-history-entry claim-id "status-updated" u"Claim status changed")
    
    (ok true)
  )
)

;; Approve claim with resolution
(define-public (approve-claim
    (claim-id uint)
    (resolution-type uint)
    (refund-amount uint)
    (replacement-product (string-ascii 64))
  )
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-claim-not-found))
    )
    (asserts! (is-claim-manufacturer claim-id tx-sender) err-not-authorized)
    (asserts! (not (is-claim-resolved claim-id)) err-claim-already-resolved)
    (asserts! (<= resolution-type resolution-store-credit) err-invalid-claim)
    
    (map-set claims
      { claim-id: claim-id }
      (merge claim { 
        status: status-approved,
        resolution-type: (some resolution-type),
        resolved-at: (some stacks-block-height)
      })
    )
    
    (map-set claim-resolutions
      { claim-id: claim-id }
      {
        resolution-type: resolution-type,
        refund-amount: refund-amount,
        replacement-product: replacement-product,
        service-provider: none,
        completion-date: stacks-block-height
      }
    )
    
    (add-claim-history-entry claim-id "claim-approved" u"Claim approved for resolution")
    
    (ok true)
  )
)

;; Reject claim
(define-public (reject-claim (claim-id uint) (reason (string-utf8 256)))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-claim-not-found))
    )
    (asserts! (is-claim-manufacturer claim-id tx-sender) err-not-authorized)
    (asserts! (not (is-claim-resolved claim-id)) err-claim-already-resolved)
    
    (map-set claims
      { claim-id: claim-id }
      (merge claim { 
        status: status-rejected,
        resolved-at: (some stacks-block-height)
      })
    )
    
    (add-claim-history-entry claim-id "claim-rejected" reason)
    
    (ok true)
  )
)

;; Complete claim resolution
(define-public (complete-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-claim-not-found))
    )
    (asserts! (is-claim-manufacturer claim-id tx-sender) err-not-authorized)
    (asserts! (is-eq (get status claim) status-approved) err-invalid-status)
    
    (map-set claims
      { claim-id: claim-id }
      (merge claim { status: status-completed })
    )
    
    (add-claim-history-entry claim-id "claim-completed" u"Claim resolution completed")
    
    (ok true)
  )
)

;; Read-only Functions

;; Get claim details
(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

;; Get claim evidence
(define-read-only (get-claim-evidence (claim-id uint) (evidence-index uint))
  (map-get? claim-evidence { claim-id: claim-id, evidence-index: evidence-index })
)

;; Get claim evidence count
(define-read-only (get-claim-evidence-count (claim-id uint))
  (default-to { count: u0 } (map-get? claim-evidence-count { claim-id: claim-id }))
)

;; Get claim history entry
(define-read-only (get-claim-history (claim-id uint) (history-index uint))
  (map-get? claim-history { claim-id: claim-id, history-index: history-index })
)

;; Get claim history count
(define-read-only (get-claim-history-count (claim-id uint))
  (default-to { count: u0 } (map-get? claim-history-count { claim-id: claim-id }))
)

;; Get user claim by index
(define-read-only (get-user-claim-by-index (user principal) (index uint))
  (map-get? user-claims { user: user, index: index })
)

;; Get user claim count
(define-read-only (get-user-claim-count (user principal))
  (default-to { count: u0 } (map-get? user-claim-count { user: user }))
)

;; Get claim resolution
(define-read-only (get-claim-resolution (claim-id uint))
  (map-get? claim-resolutions { claim-id: claim-id })
)

;; Get manufacturer claim by index
(define-read-only (get-manufacturer-claim-by-index (manufacturer principal) (index uint))
  (map-get? manufacturer-claims { manufacturer: manufacturer, index: index })
)

;; Get manufacturer claim count
(define-read-only (get-manufacturer-claim-count (manufacturer principal))
  (default-to { count: u0 } (map-get? manufacturer-claim-count { manufacturer: manufacturer }))
)

;; Get current claim ID nonce
(define-read-only (get-claim-nonce)
  (var-get claim-id-nonce)
)

;; title: claims-processor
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

