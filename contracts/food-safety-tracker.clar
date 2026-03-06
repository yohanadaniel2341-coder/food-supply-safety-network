;; Food Supply Safety Network Smart Contract
;; Blockchain-based traceability system for packaged food products

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-unauthorized (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-contaminated (err u104))
(define-constant err-not-handler (err u105))
(define-constant err-invalid-checkpoint (err u106))
(define-constant err-batch-locked (err u107))

;; Data Variables
(define-data-var batch-id-nonce uint u0)
(define-data-var checkpoint-id-nonce uint u0)
(define-data-var handler-id-nonce uint u0)
(define-data-var alert-id-nonce uint u0)

;; Data Maps

;; Product batch information
(define-map product-batches
  { batch-id: uint }
  {
    producer: principal,
    product-name: (string-ascii 100),
    product-type: (string-ascii 50),
    origin-location: (string-ascii 100),
    harvest-date: uint,
    quantity: uint,
    unit: (string-ascii 20),
    status: (string-ascii 20),
    current-handler: principal,
    registration-height: uint,
    is-active: bool
  }
)

;; Supply chain handlers (producers, processors, distributors, retailers)
(define-map handlers
  { handler-address: principal }
  {
    handler-id: uint,
    handler-type: (string-ascii 30),
    organization-name: (string-ascii 100),
    certification: (string-ascii 100),
    location: (string-ascii 100),
    is-authorized: bool,
    registration-height: uint
  }
)

;; Checkpoints for tracking product movement
(define-map checkpoints
  { checkpoint-id: uint }
  {
    batch-id: uint,
    handler: principal,
    checkpoint-type: (string-ascii 30),
    location: (string-ascii 100),
    temperature: int,
    timestamp: uint,
    notes: (string-ascii 200),
    block-height: uint
  }
)

;; Batch checkpoint index for querying
(define-map batch-checkpoints
  { batch-id: uint, checkpoint-index: uint }
  { checkpoint-id: uint }
)

;; Checkpoint count per batch
(define-map batch-checkpoint-count
  { batch-id: uint }
  { count: uint }
)

;; Contamination alerts
(define-map contamination-alerts
  { alert-id: uint }
  {
    batch-id: uint,
    reporter: principal,
    contamination-type: (string-ascii 50),
    severity: (string-ascii 20),
    description: (string-ascii 300),
    reported-at: uint,
    is-resolved: bool,
    resolution-notes: (string-ascii 200)
  }
)

;; Batch alert index
(define-map batch-alerts
  { batch-id: uint, alert-index: uint }
  { alert-id: uint }
)

;; Alert count per batch
(define-map batch-alert-count
  { batch-id: uint }
  { count: uint }
)

;; Quality certifications
(define-map quality-certifications
  { batch-id: uint, cert-index: uint }
  {
    certification-type: (string-ascii 50),
    issuer: principal,
    issued-at: uint,
    expiry: uint,
    certificate-hash: (buff 32)
  }
)

;; Certification count per batch
(define-map batch-cert-count
  { batch-id: uint }
  { count: uint }
)

;; Read-only functions

(define-read-only (get-batch-info (batch-id uint))
  (map-get? product-batches { batch-id: batch-id })
)

(define-read-only (get-handler-info (handler-address principal))
  (map-get? handlers { handler-address: handler-address })
)

(define-read-only (get-checkpoint (checkpoint-id uint))
  (map-get? checkpoints { checkpoint-id: checkpoint-id })
)

(define-read-only (get-batch-checkpoint (batch-id uint) (checkpoint-index uint))
  (match (map-get? batch-checkpoints { batch-id: batch-id, checkpoint-index: checkpoint-index })
    checkpoint-entry (map-get? checkpoints { checkpoint-id: (get checkpoint-id checkpoint-entry) })
    none
  )
)

(define-read-only (get-batch-checkpoint-count (batch-id uint))
  (default-to u0 (get count (map-get? batch-checkpoint-count { batch-id: batch-id })))
)

(define-read-only (get-contamination-alert (alert-id uint))
  (map-get? contamination-alerts { alert-id: alert-id })
)

(define-read-only (get-batch-alert (batch-id uint) (alert-index uint))
  (match (map-get? batch-alerts { batch-id: batch-id, alert-index: alert-index })
    alert-entry (map-get? contamination-alerts { alert-id: (get alert-id alert-entry) })
    none
  )
)

(define-read-only (get-batch-alert-count (batch-id uint))
  (default-to u0 (get count (map-get? batch-alert-count { batch-id: batch-id })))
)

(define-read-only (get-quality-certification (batch-id uint) (cert-index uint))
  (map-get? quality-certifications { batch-id: batch-id, cert-index: cert-index })
)

(define-read-only (get-batch-cert-count (batch-id uint))
  (default-to u0 (get count (map-get? batch-cert-count { batch-id: batch-id })))
)

(define-read-only (is-handler-authorized (handler-address principal))
  (match (map-get? handlers { handler-address: handler-address })
    handler-info (get is-authorized handler-info)
    false
  )
)

(define-read-only (get-current-batch-id)
  (var-get batch-id-nonce)
)

(define-read-only (get-current-checkpoint-id)
  (var-get checkpoint-id-nonce)
)

(define-read-only (get-current-handler-id)
  (var-get handler-id-nonce)
)

(define-read-only (get-current-alert-id)
  (var-get alert-id-nonce)
)

;; Public functions

;; Register a new supply chain handler
(define-public (register-handler 
    (handler-type (string-ascii 30))
    (organization-name (string-ascii 100))
    (certification (string-ascii 100))
    (location (string-ascii 100)))
  (let
    (
      (handler-id (+ (var-get handler-id-nonce) u1))
    )
    (asserts! (is-none (map-get? handlers { handler-address: tx-sender })) err-already-exists)
    
    (map-set handlers
      { handler-address: tx-sender }
      {
        handler-id: handler-id,
        handler-type: handler-type,
        organization-name: organization-name,
        certification: certification,
        location: location,
        is-authorized: true,
        registration-height: stacks-block-height
      }
    )
    
    (var-set handler-id-nonce handler-id)
    (ok handler-id)
  )
)

;; Register a new product batch
(define-public (register-product-batch
    (product-name (string-ascii 100))
    (product-type (string-ascii 50))
    (origin-location (string-ascii 100))
    (harvest-date uint)
    (quantity uint)
    (unit (string-ascii 20)))
  (let
    (
      (batch-id (+ (var-get batch-id-nonce) u1))
    )
    (asserts! (is-handler-authorized tx-sender) err-not-handler)
    
    (map-set product-batches
      { batch-id: batch-id }
      {
        producer: tx-sender,
        product-name: product-name,
        product-type: product-type,
        origin-location: origin-location,
        harvest-date: harvest-date,
        quantity: quantity,
        unit: unit,
        status: "active",
        current-handler: tx-sender,
        registration-height: stacks-block-height,
        is-active: true
      }
    )
    
    (map-set batch-checkpoint-count { batch-id: batch-id } { count: u0 })
    (map-set batch-alert-count { batch-id: batch-id } { count: u0 })
    (map-set batch-cert-count { batch-id: batch-id } { count: u0 })
    
    (var-set batch-id-nonce batch-id)
    (ok batch-id)
  )
)

;; Add a checkpoint to track product movement
(define-public (add-checkpoint
    (batch-id uint)
    (checkpoint-type (string-ascii 30))
    (location (string-ascii 100))
    (temperature int)
    (notes (string-ascii 200)))
  (let
    (
      (checkpoint-id (+ (var-get checkpoint-id-nonce) u1))
      (batch (unwrap! (map-get? product-batches { batch-id: batch-id }) err-not-found))
      (checkpoint-count (get-batch-checkpoint-count batch-id))
    )
    (asserts! (is-handler-authorized tx-sender) err-not-handler)
    (asserts! (get is-active batch) err-batch-locked)
    (asserts! (is-eq (get status batch) "active") err-invalid-status)
    
    (map-set checkpoints
      { checkpoint-id: checkpoint-id }
      {
        batch-id: batch-id,
        handler: tx-sender,
        checkpoint-type: checkpoint-type,
        location: location,
        temperature: temperature,
        timestamp: stacks-block-height,
        notes: notes,
        block-height: stacks-block-height
      }
    )
    
    (map-set batch-checkpoints
      { batch-id: batch-id, checkpoint-index: checkpoint-count }
      { checkpoint-id: checkpoint-id }
    )
    
    (map-set batch-checkpoint-count
      { batch-id: batch-id }
      { count: (+ checkpoint-count u1) }
    )
    
    (var-set checkpoint-id-nonce checkpoint-id)
    (ok checkpoint-id)
  )
)

;; Transfer custody of a batch to another handler
(define-public (transfer-custody (batch-id uint) (new-handler principal))
  (let
    (
      (batch (unwrap! (map-get? product-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (is-eq (get current-handler batch) tx-sender) err-unauthorized)
    (asserts! (is-handler-authorized new-handler) err-not-handler)
    (asserts! (get is-active batch) err-batch-locked)
    
    (map-set product-batches
      { batch-id: batch-id }
      (merge batch { current-handler: new-handler })
    )
    
    (ok true)
  )
)

;; Flag a batch for contamination
(define-public (flag-contamination
    (batch-id uint)
    (contamination-type (string-ascii 50))
    (severity (string-ascii 20))
    (description (string-ascii 300)))
  (let
    (
      (alert-id (+ (var-get alert-id-nonce) u1))
      (batch (unwrap! (map-get? product-batches { batch-id: batch-id }) err-not-found))
      (alert-count (get-batch-alert-count batch-id))
    )
    (asserts! (is-handler-authorized tx-sender) err-not-handler)
    
    (map-set contamination-alerts
      { alert-id: alert-id }
      {
        batch-id: batch-id,
        reporter: tx-sender,
        contamination-type: contamination-type,
        severity: severity,
        description: description,
        reported-at: stacks-block-height,
        is-resolved: false,
        resolution-notes: ""
      }
    )
    
    (map-set batch-alerts
      { batch-id: batch-id, alert-index: alert-count }
      { alert-id: alert-id }
    )
    
    (map-set batch-alert-count
      { batch-id: batch-id }
      { count: (+ alert-count u1) }
    )
    
    (map-set product-batches
      { batch-id: batch-id }
      (merge batch { status: "contaminated", is-active: false })
    )
    
    (var-set alert-id-nonce alert-id)
    (ok alert-id)
  )
)

;; Resolve contamination alert after investigation
(define-public (resolve-contamination
    (alert-id uint)
    (resolution-notes (string-ascii 200))
    (clear-batch bool))
  (let
    (
      (alert (unwrap! (map-get? contamination-alerts { alert-id: alert-id }) err-not-found))
      (batch-id (get batch-id alert))
      (batch (unwrap! (map-get? product-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (is-handler-authorized tx-sender) err-not-handler)
    (asserts! (not (get is-resolved alert)) err-invalid-status)
    
    (map-set contamination-alerts
      { alert-id: alert-id }
      (merge alert { is-resolved: true, resolution-notes: resolution-notes })
    )
    
    (if clear-batch
      (map-set product-batches
        { batch-id: batch-id }
        (merge batch { status: "cleared", is-active: true })
      )
      true
    )
    
    (ok true)
  )
)

;; Add quality certification to a batch
(define-public (add-quality-certification
    (batch-id uint)
    (certification-type (string-ascii 50))
    (expiry uint)
    (certificate-hash (buff 32)))
  (let
    (
      (batch (unwrap! (map-get? product-batches { batch-id: batch-id }) err-not-found))
      (cert-count (get-batch-cert-count batch-id))
    )
    (asserts! (is-handler-authorized tx-sender) err-not-handler)
    (asserts! (get is-active batch) err-batch-locked)
    
    (map-set quality-certifications
      { batch-id: batch-id, cert-index: cert-count }
      {
        certification-type: certification-type,
        issuer: tx-sender,
        issued-at: stacks-block-height,
        expiry: expiry,
        certificate-hash: certificate-hash
      }
    )
    
    (map-set batch-cert-count
      { batch-id: batch-id }
      { count: (+ cert-count u1) }
    )
    
    (ok cert-count)
  )
)

;; Update batch status
(define-public (update-batch-status (batch-id uint) (new-status (string-ascii 20)))
  (let
    (
      (batch (unwrap! (map-get? product-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (is-eq (get producer batch) tx-sender) err-unauthorized)
    
    (map-set product-batches
      { batch-id: batch-id }
      (merge batch { status: new-status })
    )
    
    (ok true)
  )
)

;; Deactivate a batch (permanent lock)
(define-public (deactivate-batch (batch-id uint))
  (let
    (
      (batch (unwrap! (map-get? product-batches { batch-id: batch-id }) err-not-found))
    )
    (asserts! (is-eq (get producer batch) tx-sender) err-unauthorized)
    
    (map-set product-batches
      { batch-id: batch-id }
      (merge batch { is-active: false })
    )
    
    (ok true)
  )
)

;; Revoke handler authorization (contract owner only)
(define-public (revoke-handler-authorization (handler-address principal))
  (let
    (
      (handler (unwrap! (map-get? handlers { handler-address: handler-address }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-unauthorized)
    
    (map-set handlers
      { handler-address: handler-address }
      (merge handler { is-authorized: false })
    )
    
    (ok true)
  )
)

;; Restore handler authorization (contract owner only)
(define-public (restore-handler-authorization (handler-address principal))
  (let
    (
      (handler (unwrap! (map-get? handlers { handler-address: handler-address }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-unauthorized)
    
    (map-set handlers
      { handler-address: handler-address }
      (merge handler { is-authorized: true })
    )
    
    (ok true)
  )
)

;; title: food-safety-tracker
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

