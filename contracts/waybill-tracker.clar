;; Waybill Tracker Contract
;; Manages the lifecycle of shipments and waybill documentation

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u1001))
(define-constant ERR-WAYBILL-EXISTS (err u1002))
(define-constant ERR-WAYBILL-NOT-FOUND (err u1003))
(define-constant ERR-INVALID-STATUS (err u1004))
(define-constant ERR-CHECKPOINT-NOT-FOUND (err u1005))
(define-constant ERR-INVALID-CARRIER (err u1006))
(define-constant ERR-SHIPMENT-DELIVERED (err u1007))
(define-constant ERR-INVALID-TIMESTAMP (err u1008))
(define-constant ERR-UNAUTHORIZED-VERIFIER (err u1009))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Shipment status constants
(define-constant STATUS-CREATED u0)
(define-constant STATUS-IN-TRANSIT u1)
(define-constant STATUS-AT-CHECKPOINT u2)
(define-constant STATUS-DELIVERED u3)
(define-constant STATUS-DISPUTED u4)

;; Waybill records
(define-map waybills (string-ascii 50) {
  shipper: principal,
  carrier: principal,
  goods-description: (string-ascii 200),
  declared-value: uint,
  origin: (string-ascii 100),
  destination: (string-ascii 100),
  status: uint,
  created-at: uint,
  expected-delivery: uint,
  actual-delivery: (optional uint),
  current-location: (optional (string-ascii 100))
})

;; Checkpoint verifications
(define-map checkpoint-verifications { waybill-id: (string-ascii 50), checkpoint-id: (string-ascii 50) } {
  verifier: principal,
  timestamp: uint,
  status: uint,
  notes: (string-ascii 500),
  goods-condition: (string-ascii 100)
})

;; Carrier assignments
(define-map carrier-assignments (string-ascii 50) {
  current-carrier: principal,
  assignment-date: uint,
  previous-carrier: (optional principal)
})

;; Shipper waybills index
(define-map shipper-waybills principal (list 1000 (string-ascii 50)))

;; Carrier waybills index
(define-map carrier-waybills principal (list 1000 (string-ascii 50)))

;; Verification history
(define-map verification-history (string-ascii 50) (list 100 { checkpoint-id: (string-ascii 50), timestamp: uint, verifier: principal }))

;; Dispute records
(define-map dispute-records (string-ascii 50) {
  disputed-by: principal,
  dispute-reason: (string-ascii 500),
  dispute-date: uint,
  resolved: bool,
  resolution-notes: (optional (string-ascii 500))
})

;; Performance metrics
(define-map carrier-metrics principal {
  total-shipments: uint,
  completed-shipments: uint,
  disputed-shipments: uint,
  average-delivery-time: uint
})

;; Read-only functions

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner))

;; Get waybill information
(define-read-only (get-waybill (waybill-id (string-ascii 50)))
  (map-get? waybills waybill-id))

;; Get checkpoint verification
(define-read-only (get-checkpoint-verification (waybill-id (string-ascii 50)) (checkpoint-id (string-ascii 50)))
  (map-get? checkpoint-verifications { waybill-id: waybill-id, checkpoint-id: checkpoint-id }))

;; Get carrier assignment
(define-read-only (get-carrier-assignment (waybill-id (string-ascii 50)))
  (map-get? carrier-assignments waybill-id))

;; Get shipper waybills
(define-read-only (get-shipper-waybills (shipper principal))
  (default-to (list) (map-get? shipper-waybills shipper)))

;; Get carrier waybills
(define-read-only (get-carrier-waybills (carrier principal))
  (default-to (list) (map-get? carrier-waybills carrier)))

;; Get verification history
(define-read-only (get-verification-history (waybill-id (string-ascii 50)))
  (default-to (list) (map-get? verification-history waybill-id)))

;; Get dispute record
(define-read-only (get-dispute-record (waybill-id (string-ascii 50)))
  (map-get? dispute-records waybill-id))

;; Get carrier metrics
(define-read-only (get-carrier-metrics (carrier principal))
  (map-get? carrier-metrics carrier))

;; Check if waybill exists
(define-read-only (waybill-exists (waybill-id (string-ascii 50)))
  (is-some (map-get? waybills waybill-id)))

;; Get waybill status
(define-read-only (get-waybill-status (waybill-id (string-ascii 50)))
  (match (map-get? waybills waybill-id)
    waybill-data (ok (get status waybill-data))
    ERR-WAYBILL-NOT-FOUND))

;; Check if shipment is delivered
(define-read-only (is-delivered (waybill-id (string-ascii 50)))
  (match (map-get? waybills waybill-id)
    waybill-data (is-eq (get status waybill-data) STATUS-DELIVERED)
    false))

;; Private functions

;; Add waybill to shipper index
(define-private (add-to-shipper-index (shipper principal) (waybill-id (string-ascii 50)))
  (let ((current-waybills (default-to (list) (map-get? shipper-waybills shipper))))
    (map-set shipper-waybills shipper (unwrap-panic (as-max-len? (append current-waybills waybill-id) u1000)))))

;; Add waybill to carrier index
(define-private (add-to-carrier-index (carrier principal) (waybill-id (string-ascii 50)))
  (let ((current-waybills (default-to (list) (map-get? carrier-waybills carrier))))
    (map-set carrier-waybills carrier (unwrap-panic (as-max-len? (append current-waybills waybill-id) u1000)))))

;; Update verification history
(define-private (update-verification-history (waybill-id (string-ascii 50)) (checkpoint-id (string-ascii 50)) (verifier principal))
  (let ((current-history (default-to (list) (map-get? verification-history waybill-id)))
        (new-entry { checkpoint-id: checkpoint-id, timestamp: stacks-block-height, verifier: verifier }))
    (map-set verification-history waybill-id (unwrap-panic (as-max-len? (append current-history new-entry) u100)))))

;; Update carrier metrics
(define-private (update-carrier-metrics (carrier principal) (completed bool) (disputed bool))
  (let ((current-metrics (default-to { total-shipments: u0, completed-shipments: u0, disputed-shipments: u0, average-delivery-time: u0 } 
                                    (map-get? carrier-metrics carrier)))
        (total (+ (get total-shipments current-metrics) u1))
        (completed-count (if completed (+ (get completed-shipments current-metrics) u1) (get completed-shipments current-metrics)))
        (disputed-count (if disputed (+ (get disputed-shipments current-metrics) u1) (get disputed-shipments current-metrics))))
    (map-set carrier-metrics carrier {
      total-shipments: total,
      completed-shipments: completed-count,
      disputed-shipments: disputed-count,
      average-delivery-time: (get average-delivery-time current-metrics)
    })))

;; Public functions

;; Update contract owner (admin only)
(define-public (set-contract-owner (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (var-set contract-owner new-owner)
    (ok true)))

;; Create new waybill
(define-public (create-waybill 
  (waybill-id (string-ascii 50))
  (carrier principal)
  (goods-description (string-ascii 200))
  (declared-value uint)
  (origin (string-ascii 100))
  (destination (string-ascii 100))
  (expected-delivery uint))
  (begin
    ;; Check if waybill already exists
    (asserts! (is-none (map-get? waybills waybill-id)) ERR-WAYBILL-EXISTS)
    
    ;; Validate expected delivery is in the future
    (asserts! (> expected-delivery stacks-block-height) ERR-INVALID-TIMESTAMP)
    
    ;; Create waybill record
    (map-set waybills waybill-id {
      shipper: tx-sender,
      carrier: carrier,
      goods-description: goods-description,
      declared-value: declared-value,
      origin: origin,
      destination: destination,
      status: STATUS-CREATED,
      created-at: stacks-block-height,
      expected-delivery: expected-delivery,
      actual-delivery: none,
      current-location: (some origin)
    })
    
    ;; Create carrier assignment
    (map-set carrier-assignments waybill-id {
      current-carrier: carrier,
      assignment-date: stacks-block-height,
      previous-carrier: none
    })
    
    ;; Update indexes
    (add-to-shipper-index tx-sender waybill-id)
    (add-to-carrier-index carrier waybill-id)
    
    (ok waybill-id)))

;; Update shipment status
(define-public (update-status (waybill-id (string-ascii 50)) (new-status uint) (location (optional (string-ascii 100))))
  (let ((waybill-data (unwrap! (map-get? waybills waybill-id) ERR-WAYBILL-NOT-FOUND))
        (carrier-assignment (unwrap! (map-get? carrier-assignments waybill-id) ERR-WAYBILL-NOT-FOUND)))
    (begin
      ;; Check authorization (carrier or contract owner)
      (asserts! (or (is-eq tx-sender (get current-carrier carrier-assignment))
                   (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
      
      ;; Validate status transition
      (asserts! (or (is-eq new-status STATUS-IN-TRANSIT)
                   (is-eq new-status STATUS-AT-CHECKPOINT)
                   (is-eq new-status STATUS-DELIVERED)
                   (is-eq new-status STATUS-DISPUTED)) ERR-INVALID-STATUS)
      
      ;; Update waybill
      (map-set waybills waybill-id (merge waybill-data {
        status: new-status,
        current-location: location,
        actual-delivery: (if (is-eq new-status STATUS-DELIVERED) (some stacks-block-height) (get actual-delivery waybill-data))
      }))
      
      ;; Update carrier metrics if delivered
      (if (is-eq new-status STATUS-DELIVERED)
        (update-carrier-metrics (get current-carrier carrier-assignment) true false)
        true)
      
      (ok true))))

;; Verify shipment at checkpoint
(define-public (verify-at-checkpoint 
  (waybill-id (string-ascii 50))
  (checkpoint-id (string-ascii 50))
  (goods-condition (string-ascii 100))
  (notes (string-ascii 500)))
  (let ((waybill-data (unwrap! (map-get? waybills waybill-id) ERR-WAYBILL-NOT-FOUND)))
    (begin
      ;; Check if shipment is not already delivered
      (asserts! (not (is-eq (get status waybill-data) STATUS-DELIVERED)) ERR-SHIPMENT-DELIVERED)
      
      ;; Record checkpoint verification
      (map-set checkpoint-verifications { waybill-id: waybill-id, checkpoint-id: checkpoint-id } {
        verifier: tx-sender,
        timestamp: stacks-block-height,
        status: STATUS-AT-CHECKPOINT,
        notes: notes,
        goods-condition: goods-condition
      })
      
      ;; Update verification history
      (update-verification-history waybill-id checkpoint-id tx-sender)
      
      ;; Update waybill status
      (map-set waybills waybill-id (merge waybill-data {
        status: STATUS-AT-CHECKPOINT,
        current-location: (some checkpoint-id)
      }))
      
      (ok true))))

;; Transfer carrier responsibility
(define-public (transfer-carrier (waybill-id (string-ascii 50)) (new-carrier principal))
  (let ((waybill-data (unwrap! (map-get? waybills waybill-id) ERR-WAYBILL-NOT-FOUND))
        (carrier-assignment (unwrap! (map-get? carrier-assignments waybill-id) ERR-WAYBILL-NOT-FOUND)))
    (begin
      ;; Check authorization (current carrier or shipper)
      (asserts! (or (is-eq tx-sender (get current-carrier carrier-assignment))
                   (is-eq tx-sender (get shipper waybill-data))) ERR-NOT-AUTHORIZED)
      
      ;; Check if shipment is not delivered
      (asserts! (not (is-eq (get status waybill-data) STATUS-DELIVERED)) ERR-SHIPMENT-DELIVERED)
      
      ;; Update carrier assignment
      (map-set carrier-assignments waybill-id {
        current-carrier: new-carrier,
        assignment-date: stacks-block-height,
        previous-carrier: (some (get current-carrier carrier-assignment))
      })
      
      ;; Update carrier index
      (add-to-carrier-index new-carrier waybill-id)
      
      (ok true))))

;; Confirm delivery
(define-public (confirm-delivery (waybill-id (string-ascii 50)))
  (let ((waybill-data (unwrap! (map-get? waybills waybill-id) ERR-WAYBILL-NOT-FOUND))
        (carrier-assignment (unwrap! (map-get? carrier-assignments waybill-id) ERR-WAYBILL-NOT-FOUND)))
    (begin
      ;; Check authorization (carrier only)
      (asserts! (is-eq tx-sender (get current-carrier carrier-assignment)) ERR-NOT-AUTHORIZED)
      
      ;; Update waybill to delivered status
      (map-set waybills waybill-id (merge waybill-data {
        status: STATUS-DELIVERED,
        actual-delivery: (some stacks-block-height),
        current-location: (some (get destination waybill-data))
      }))
      
      ;; Update carrier metrics
      (update-carrier-metrics (get current-carrier carrier-assignment) true false)
      
      (ok true))))

;; Create dispute
(define-public (create-dispute (waybill-id (string-ascii 50)) (dispute-reason (string-ascii 500)))
  (let ((waybill-data (unwrap! (map-get? waybills waybill-id) ERR-WAYBILL-NOT-FOUND)))
    (begin
      ;; Check authorization (shipper or carrier)
      (asserts! (or (is-eq tx-sender (get shipper waybill-data))
                   (is-eq tx-sender (get carrier waybill-data))) ERR-NOT-AUTHORIZED)
      
      ;; Create dispute record
      (map-set dispute-records waybill-id {
        disputed-by: tx-sender,
        dispute-reason: dispute-reason,
        dispute-date: stacks-block-height,
        resolved: false,
        resolution-notes: none
      })
      
      ;; Update waybill status
      (map-set waybills waybill-id (merge waybill-data {
        status: STATUS-DISPUTED
      }))
      
      (ok true))))

;; Resolve dispute (admin only)
(define-public (resolve-dispute (waybill-id (string-ascii 50)) (resolution-notes (string-ascii 500)))
  (let ((dispute-data (unwrap! (map-get? dispute-records waybill-id) ERR-WAYBILL-NOT-FOUND))
        (waybill-data (unwrap! (map-get? waybills waybill-id) ERR-WAYBILL-NOT-FOUND)))
    (begin
      ;; Check authorization (admin only)
      (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
      
      ;; Update dispute record
      (map-set dispute-records waybill-id (merge dispute-data {
        resolved: true,
        resolution-notes: (some resolution-notes)
      }))
      
      ;; Update waybill status back to previous status
      (map-set waybills waybill-id (merge waybill-data {
        status: STATUS-IN-TRANSIT
      }))
      
      (ok true))))

