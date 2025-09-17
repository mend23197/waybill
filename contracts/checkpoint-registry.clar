;; Checkpoint Registry Contract
;; Manages checkpoint infrastructure and verification authority

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u2001))
(define-constant ERR-CHECKPOINT-EXISTS (err u2002))
(define-constant ERR-CHECKPOINT-NOT-FOUND (err u2003))
(define-constant ERR-VERIFIER-EXISTS (err u2004))
(define-constant ERR-VERIFIER-NOT-FOUND (err u2005))
(define-constant ERR-INVALID-COORDINATES (err u2006))
(define-constant ERR-CHECKPOINT-INACTIVE (err u2007))
(define-constant ERR-UNAUTHORIZED-VERIFIER (err u2008))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Checkpoint counter
(define-data-var checkpoint-counter uint u0)

;; Checkpoint status constants
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-INACTIVE u2)
(define-constant STATUS-MAINTENANCE u3)

;; Checkpoint registry
(define-map checkpoints (string-ascii 50) {
  name: (string-ascii 100),
  location: (string-ascii 200),
  coordinates: { latitude: int, longitude: int },
  operator: principal,
  status: uint,
  created-at: uint,
  last-updated: uint,
  verification-count: uint,
  service-area: (string-ascii 100)
})

;; Authorized verifiers for each checkpoint
(define-map checkpoint-verifiers { checkpoint-id: (string-ascii 50), verifier: principal } {
  authorized-by: principal,
  authorized-at: uint,
  access-level: uint,
  status: uint
})

;; Verifier profiles
(define-map verifier-profiles principal {
  name: (string-ascii 100),
  contact-info: (string-ascii 200),
  certification-level: uint,
  total-verifications: uint,
  registered-at: uint,
  status: uint
})

;; Checkpoint performance metrics
(define-map checkpoint-metrics (string-ascii 50) {
  total-verifications: uint,
  average-processing-time: uint,
  successful-verifications: uint,
  disputed-verifications: uint,
  uptime-percentage: uint
})

;; Geographic regions
(define-map geographic-regions (string-ascii 100) {
  region-name: (string-ascii 100),
  coordinates: { north: int, south: int, east: int, west: int },
  checkpoint-count: uint,
  manager: principal
})

;; Checkpoint schedules
(define-map checkpoint-schedules (string-ascii 50) {
  operating-hours: (string-ascii 100),
  days-of-week: (list 7 bool),
  seasonal-schedule: (optional (string-ascii 200)),
  maintenance-window: (optional (string-ascii 100))
})

;; Verifier assignments by checkpoint
(define-map checkpoint-verifier-list (string-ascii 50) (list 50 principal))

;; Checkpoints by region
(define-map region-checkpoints (string-ascii 100) (list 200 (string-ascii 50)))

;; Access level constants
(define-constant ACCESS-BASIC u1)
(define-constant ACCESS-ADVANCED u2)
(define-constant ACCESS-ADMIN u3)

;; Read-only functions

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner))

;; Get checkpoint information
(define-read-only (get-checkpoint (checkpoint-id (string-ascii 50)))
  (map-get? checkpoints checkpoint-id))

;; Get checkpoint verifier authorization
(define-read-only (get-verifier-authorization (checkpoint-id (string-ascii 50)) (verifier principal))
  (map-get? checkpoint-verifiers { checkpoint-id: checkpoint-id, verifier: verifier }))

;; Get verifier profile
(define-read-only (get-verifier-profile (verifier principal))
  (map-get? verifier-profiles verifier))

;; Get checkpoint metrics
(define-read-only (get-checkpoint-metrics (checkpoint-id (string-ascii 50)))
  (map-get? checkpoint-metrics checkpoint-id))

;; Get geographic region
(define-read-only (get-geographic-region (region-id (string-ascii 100)))
  (map-get? geographic-regions region-id))

;; Get checkpoint schedule
(define-read-only (get-checkpoint-schedule (checkpoint-id (string-ascii 50)))
  (map-get? checkpoint-schedules checkpoint-id))

;; Get checkpoint verifiers
(define-read-only (get-checkpoint-verifiers (checkpoint-id (string-ascii 50)))
  (default-to (list) (map-get? checkpoint-verifier-list checkpoint-id)))

;; Get checkpoints in region
(define-read-only (get-region-checkpoints (region-id (string-ascii 100)))
  (default-to (list) (map-get? region-checkpoints region-id)))

;; Check if checkpoint exists
(define-read-only (checkpoint-exists (checkpoint-id (string-ascii 50)))
  (is-some (map-get? checkpoints checkpoint-id)))

;; Check if verifier is authorized for checkpoint
(define-read-only (is-verifier-authorized (checkpoint-id (string-ascii 50)) (verifier principal))
  (match (map-get? checkpoint-verifiers { checkpoint-id: checkpoint-id, verifier: verifier })
    auth-data (is-eq (get status auth-data) STATUS-ACTIVE)
    false))

;; Check if checkpoint is active
(define-read-only (is-checkpoint-active (checkpoint-id (string-ascii 50)))
  (match (map-get? checkpoints checkpoint-id)
    checkpoint-data (is-eq (get status checkpoint-data) STATUS-ACTIVE)
    false))

;; Get next checkpoint ID
(define-read-only (get-next-checkpoint-id)
  (+ (var-get checkpoint-counter) u1))

;; Private functions

;; Add checkpoint to region
(define-private (add-checkpoint-to-region (region-id (string-ascii 100)) (checkpoint-id (string-ascii 50)))
  (let ((current-checkpoints (default-to (list) (map-get? region-checkpoints region-id))))
    (map-set region-checkpoints region-id (unwrap-panic (as-max-len? (append current-checkpoints checkpoint-id) u200)))))

;; Add verifier to checkpoint list
(define-private (add-verifier-to-checkpoint (checkpoint-id (string-ascii 50)) (verifier principal))
  (let ((current-verifiers (default-to (list) (map-get? checkpoint-verifier-list checkpoint-id))))
    (map-set checkpoint-verifier-list checkpoint-id (unwrap-panic (as-max-len? (append current-verifiers verifier) u50)))))

;; Update checkpoint metrics
(define-private (update-checkpoint-metrics (checkpoint-id (string-ascii 50)) (verification-successful bool))
  (let ((current-metrics (default-to { total-verifications: u0, average-processing-time: u0, successful-verifications: u0, disputed-verifications: u0, uptime-percentage: u100 } 
                                    (map-get? checkpoint-metrics checkpoint-id)))
        (total (+ (get total-verifications current-metrics) u1))
        (successful (if verification-successful (+ (get successful-verifications current-metrics) u1) (get successful-verifications current-metrics))))
    (map-set checkpoint-metrics checkpoint-id {
      total-verifications: total,
      average-processing-time: (get average-processing-time current-metrics),
      successful-verifications: successful,
      disputed-verifications: (get disputed-verifications current-metrics),
      uptime-percentage: (get uptime-percentage current-metrics)
    })))

;; Update verifier statistics
(define-private (update-verifier-stats (verifier principal))
  (match (map-get? verifier-profiles verifier)
    verifier-data
    (map-set verifier-profiles verifier (merge verifier-data {
      total-verifications: (+ (get total-verifications verifier-data) u1)
    }))
    false))

;; Public functions

;; Update contract owner (admin only)
(define-public (set-contract-owner (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (var-set contract-owner new-owner)
    (ok true)))

;; Register new checkpoint
(define-public (register-checkpoint 
  (checkpoint-id (string-ascii 50))
  (name (string-ascii 100))
  (location (string-ascii 200))
  (latitude int)
  (longitude int)
  (service-area (string-ascii 100)))
  (begin
    ;; Check if checkpoint already exists
    (asserts! (is-none (map-get? checkpoints checkpoint-id)) ERR-CHECKPOINT-EXISTS)
    
    ;; Validate coordinates (basic validation)
    (asserts! (and (>= latitude -90000000) (<= latitude 90000000)) ERR-INVALID-COORDINATES)
    (asserts! (and (>= longitude -180000000) (<= longitude 180000000)) ERR-INVALID-COORDINATES)
    
    ;; Create checkpoint record
    (map-set checkpoints checkpoint-id {
      name: name,
      location: location,
      coordinates: { latitude: latitude, longitude: longitude },
      operator: tx-sender,
      status: STATUS-ACTIVE,
      created-at: stacks-block-height,
      last-updated: stacks-block-height,
      verification-count: u0,
      service-area: service-area
    })
    
    ;; Initialize checkpoint metrics
    (map-set checkpoint-metrics checkpoint-id {
      total-verifications: u0,
      average-processing-time: u0,
      successful-verifications: u0,
      disputed-verifications: u0,
      uptime-percentage: u100
    })
    
    ;; Add to region (simplified - using service-area as region)
    (add-checkpoint-to-region service-area checkpoint-id)
    
    ;; Update counter
    (var-set checkpoint-counter (+ (var-get checkpoint-counter) u1))
    
    (ok checkpoint-id)))

;; Register verifier profile
(define-public (register-verifier 
  (name (string-ascii 100))
  (contact-info (string-ascii 200))
  (certification-level uint))
  (begin
    ;; Check if verifier already exists
    (asserts! (is-none (map-get? verifier-profiles tx-sender)) ERR-VERIFIER-EXISTS)
    
    ;; Create verifier profile
    (map-set verifier-profiles tx-sender {
      name: name,
      contact-info: contact-info,
      certification-level: certification-level,
      total-verifications: u0,
      registered-at: stacks-block-height,
      status: STATUS-ACTIVE
    })
    
    (ok tx-sender)))

;; Authorize verifier for checkpoint
(define-public (authorize-verifier 
  (checkpoint-id (string-ascii 50))
  (verifier principal)
  (access-level uint))
  (let ((checkpoint-data (unwrap! (map-get? checkpoints checkpoint-id) ERR-CHECKPOINT-NOT-FOUND)))
    (begin
      ;; Check authorization (checkpoint operator or admin)
      (asserts! (or (is-eq tx-sender (get operator checkpoint-data))
                   (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
      
      ;; Check if verifier profile exists
      (asserts! (is-some (map-get? verifier-profiles verifier)) ERR-VERIFIER-NOT-FOUND)
      
      ;; Authorize verifier
      (map-set checkpoint-verifiers { checkpoint-id: checkpoint-id, verifier: verifier } {
        authorized-by: tx-sender,
        authorized-at: stacks-block-height,
        access-level: access-level,
        status: STATUS-ACTIVE
      })
      
      ;; Add to checkpoint verifier list
      (add-verifier-to-checkpoint checkpoint-id verifier)
      
      (ok true))))

;; Update checkpoint status
(define-public (update-checkpoint-status (checkpoint-id (string-ascii 50)) (new-status uint))
  (let ((checkpoint-data (unwrap! (map-get? checkpoints checkpoint-id) ERR-CHECKPOINT-NOT-FOUND)))
    (begin
      ;; Check authorization (checkpoint operator or admin)
      (asserts! (or (is-eq tx-sender (get operator checkpoint-data))
                   (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
      
      ;; Validate status
      (asserts! (or (is-eq new-status STATUS-ACTIVE)
                   (is-eq new-status STATUS-INACTIVE)
                   (is-eq new-status STATUS-MAINTENANCE)) ERR-INVALID-COORDINATES)
      
      ;; Update checkpoint
      (map-set checkpoints checkpoint-id (merge checkpoint-data {
        status: new-status,
        last-updated: stacks-block-height
      }))
      
      (ok true))))

;; Set checkpoint schedule
(define-public (set-checkpoint-schedule 
  (checkpoint-id (string-ascii 50))
  (operating-hours (string-ascii 100))
  (days-of-week (list 7 bool))
  (seasonal-schedule (optional (string-ascii 200))))
  (let ((checkpoint-data (unwrap! (map-get? checkpoints checkpoint-id) ERR-CHECKPOINT-NOT-FOUND)))
    (begin
      ;; Check authorization (checkpoint operator or admin)
      (asserts! (or (is-eq tx-sender (get operator checkpoint-data))
                   (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
      
      ;; Set schedule
      (map-set checkpoint-schedules checkpoint-id {
        operating-hours: operating-hours,
        days-of-week: days-of-week,
        seasonal-schedule: seasonal-schedule,
        maintenance-window: none
      })
      
      (ok true))))

;; Register geographic region
(define-public (register-region 
  (region-id (string-ascii 100))
  (region-name (string-ascii 100))
  (north int)
  (south int)
  (east int)
  (west int))
  (begin
    ;; Check authorization (admin only)
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    
    ;; Validate coordinates
    (asserts! (and (> north south) (> east west)) ERR-INVALID-COORDINATES)
    
    ;; Register region
    (map-set geographic-regions region-id {
      region-name: region-name,
      coordinates: { north: north, south: south, east: east, west: west },
      checkpoint-count: u0,
      manager: tx-sender
    })
    
    (ok region-id)))

;; Record verification activity
(define-public (record-verification 
  (checkpoint-id (string-ascii 50))
  (waybill-id (string-ascii 50))
  (verification-successful bool))
  (let ((checkpoint-data (unwrap! (map-get? checkpoints checkpoint-id) ERR-CHECKPOINT-NOT-FOUND)))
    (begin
      ;; Check if verifier is authorized
      (asserts! (is-verifier-authorized checkpoint-id tx-sender) ERR-UNAUTHORIZED-VERIFIER)
      
      ;; Check if checkpoint is active
      (asserts! (is-checkpoint-active checkpoint-id) ERR-CHECKPOINT-INACTIVE)
      
      ;; Update checkpoint verification count
      (map-set checkpoints checkpoint-id (merge checkpoint-data {
        verification-count: (+ (get verification-count checkpoint-data) u1),
        last-updated: stacks-block-height
      }))
      
      ;; Update metrics
      (update-checkpoint-metrics checkpoint-id verification-successful)
      
      ;; Update verifier stats
      (update-verifier-stats tx-sender)
      
      (ok true))))

;; Revoke verifier authorization
(define-public (revoke-verifier-authorization 
  (checkpoint-id (string-ascii 50))
  (verifier principal))
  (let ((checkpoint-data (unwrap! (map-get? checkpoints checkpoint-id) ERR-CHECKPOINT-NOT-FOUND))
        (auth-data (unwrap! (map-get? checkpoint-verifiers { checkpoint-id: checkpoint-id, verifier: verifier }) ERR-VERIFIER-NOT-FOUND)))
    (begin
      ;; Check authorization (checkpoint operator or admin)
      (asserts! (or (is-eq tx-sender (get operator checkpoint-data))
                   (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
      
      ;; Revoke authorization
      (map-set checkpoint-verifiers { checkpoint-id: checkpoint-id, verifier: verifier } (merge auth-data {
        status: STATUS-INACTIVE
      }))
      
      (ok true))))

;; Update checkpoint location
(define-public (update-checkpoint-location 
  (checkpoint-id (string-ascii 50))
  (new-location (string-ascii 200))
  (new-latitude int)
  (new-longitude int))
  (let ((checkpoint-data (unwrap! (map-get? checkpoints checkpoint-id) ERR-CHECKPOINT-NOT-FOUND)))
    (begin
      ;; Check authorization (checkpoint operator or admin)
      (asserts! (or (is-eq tx-sender (get operator checkpoint-data))
                   (is-eq tx-sender (var-get contract-owner))) ERR-NOT-AUTHORIZED)
      
      ;; Validate coordinates
      (asserts! (and (>= new-latitude -90000000) (<= new-latitude 90000000)) ERR-INVALID-COORDINATES)
      (asserts! (and (>= new-longitude -180000000) (<= new-longitude 180000000)) ERR-INVALID-COORDINATES)
      
      ;; Update checkpoint
      (map-set checkpoints checkpoint-id (merge checkpoint-data {
        location: new-location,
        coordinates: { latitude: new-latitude, longitude: new-longitude },
        last-updated: stacks-block-height
      }))
      
      (ok true))))

