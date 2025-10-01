;; title: usage-optimization-controller
;; version: 1.0.0
;; summary: Smart water usage optimization for agriculture, industry, and municipal systems
;; description: Intelligent water allocation and usage pattern analysis system

;; constants
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-CONSUMER-NOT-FOUND (err u101))
(define-constant ERR-INVALID-USAGE (err u102))
(define-constant ERR-ALLOCATION-EXCEEDED (err u103))
(define-constant ERR-SECTOR-NOT-FOUND (err u104))

(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-CONSUMERS u5000)
(define-constant EFFICIENCY-THRESHOLD u80) ;; 80% efficiency target
(define-constant PEAK-USAGE-MULTIPLIER u150) ;; 150% of base rate during peak

;; Sector types
(define-constant AGRICULTURE u1)
(define-constant INDUSTRIAL u2)
(define-constant MUNICIPAL u3)
(define-constant RESIDENTIAL u4)

;; data vars
(define-data-var consumer-counter uint u0)
(define-data-var optimization-counter uint u0)
(define-data-var total-allocated-water uint u0)
(define-data-var system-efficiency uint u75)
(define-data-var peak-hours bool false)

;; data maps
(define-map water-consumers
  uint
  {
    owner: principal,
    sector: uint,
    location: {latitude: int, longitude: int},
    baseline-allocation: uint,
    current-allocation: uint,
    efficiency-rating: uint,
    last-optimization: uint,
    registration-date: uint,
    active: bool
  }
)

(define-map usage-records
  {consumer-id: uint, period: uint}
  {
    actual-usage: uint,
    allocated-amount: uint,
    efficiency: uint,
    peak-usage: uint,
    conservation-score: uint,
    timestamp: uint
  }
)

(define-map sector-allocations
  uint
  {
    total-allocation: uint,
    active-consumers: uint,
    average-efficiency: uint,
    priority-level: uint,
    seasonal-modifier: uint
  }
)

(define-map optimization-recommendations
  uint
  {
    consumer-id: uint,
    recommendation-type: (string-ascii 50),
    potential-savings: uint,
    implementation-cost: uint,
    roi-estimate: uint,
    timestamp: uint,
    status: (string-ascii 20)
  }
)

(define-map authorized-controllers principal bool)

;; public functions
(define-public (register-consumer
  (sector uint)
  (location-lat int)
  (location-lon int)
  (requested-allocation uint))
  (let (
    (consumer-id (+ (var-get consumer-counter) u1))
    (current-block u1000)
    (base-allocation (calculate-base-allocation sector requested-allocation))
  )
    (asserts! (< (var-get consumer-counter) MAX-CONSUMERS) (err u200))
    (asserts! (and (>= sector u1) (<= sector u4)) (err u201))
    (asserts! (> requested-allocation u0) ERR-INVALID-USAGE)
    
    (map-set water-consumers consumer-id {
      owner: tx-sender,
      sector: sector,
      location: {latitude: location-lat, longitude: location-lon},
      baseline-allocation: base-allocation,
      current-allocation: base-allocation,
      efficiency-rating: u70,
      last-optimization: current-block,
      registration-date: current-block,
      active: true
    })
    
    ;; Update sector allocation
    (unwrap-panic (update-sector-allocation sector base-allocation true))
    
    (var-set consumer-counter consumer-id)
    (var-set total-allocated-water (+ (var-get total-allocated-water) base-allocation))
    (ok consumer-id)
  )
)

(define-public (record-usage
  (consumer-id uint)
  (period uint)
  (actual-usage uint)
  (peak-usage uint))
  (let (
    (consumer-info (unwrap! (map-get? water-consumers consumer-id) ERR-CONSUMER-NOT-FOUND))
    (current-allocation (get current-allocation consumer-info))
    (efficiency (calculate-efficiency actual-usage current-allocation))
    (conservation-score (calculate-conservation-score actual-usage current-allocation peak-usage))
    (current-block u1000)
  )
    (asserts! (or (is-eq tx-sender (get owner consumer-info))
                  (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-controllers tx-sender)))
              ERR-UNAUTHORIZED)
    (asserts! (get active consumer-info) (err u202))
    (asserts! (> actual-usage u0) ERR-INVALID-USAGE)
    
    ;; Record usage data
    (map-set usage-records 
      {consumer-id: consumer-id, period: period}
      {
        actual-usage: actual-usage,
        allocated-amount: current-allocation,
        efficiency: efficiency,
        peak-usage: peak-usage,
        conservation-score: conservation-score,
        timestamp: current-block
      }
    )
    
    ;; Update consumer efficiency rating
    (map-set water-consumers consumer-id
      (merge consumer-info {efficiency-rating: efficiency})
    )
    
    ;; Generate optimization recommendations if needed
    (if (< efficiency EFFICIENCY-THRESHOLD)
      (unwrap-panic (generate-optimization-recommendation consumer-id efficiency))
      u0
    )
    
    (ok true)
  )
)

(define-public (optimize-allocation (consumer-id uint))
  (let (
    (consumer-info (unwrap! (map-get? water-consumers consumer-id) ERR-CONSUMER-NOT-FOUND))
    (current-efficiency (get efficiency-rating consumer-info))
    (current-allocation (get current-allocation consumer-info))
    (new-allocation (calculate-optimized-allocation consumer-id current-efficiency))
    (current-block u1000)
  )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-controllers tx-sender)))
              ERR-UNAUTHORIZED)
    (asserts! (get active consumer-info) (err u202))
    
    ;; Update allocation
    (map-set water-consumers consumer-id
      (merge consumer-info {
        current-allocation: new-allocation,
        last-optimization: current-block
      })
    )
    
    ;; Update total allocated water
    (var-set total-allocated-water 
      (+ (- (var-get total-allocated-water) current-allocation) new-allocation))
    
    ;; Update sector allocation
    (unwrap-panic (update-sector-allocation-after-optimization 
           (get sector consumer-info) 
           (to-int (- new-allocation current-allocation))))
    
    (ok new-allocation)
  )
)

(define-public (set-peak-hours (is-peak bool))
  (begin
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-controllers tx-sender)))
              ERR-UNAUTHORIZED)
    (var-set peak-hours is-peak)
    (ok true)
  )
)

(define-public (update-sector-priority
  (sector uint)
  (priority-level uint))
  (let (
    (sector-info (unwrap! (map-get? sector-allocations sector) ERR-SECTOR-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (and (>= sector u1) (<= sector u4)) (err u201))
    (asserts! (and (>= priority-level u1) (<= priority-level u5)) (err u203))
    
    (map-set sector-allocations sector
      (merge sector-info {priority-level: priority-level})
    )
    (ok true)
  )
)

(define-public (authorize-controller (controller principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set authorized-controllers controller true)
    (ok true)
  )
)

(define-public (revoke-controller (controller principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-delete authorized-controllers controller)
    (ok true)
  )
)

(define-public (deactivate-consumer (consumer-id uint))
  (let (
    (consumer-info (unwrap! (map-get? water-consumers consumer-id) ERR-CONSUMER-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender (get owner consumer-info))
                  (is-eq tx-sender CONTRACT-OWNER))
              ERR-UNAUTHORIZED)
    
    (map-set water-consumers consumer-id
      (merge consumer-info {active: false})
    )
    
    ;; Update sector allocation
    (unwrap-panic (update-sector-allocation 
           (get sector consumer-info)
           (get current-allocation consumer-info)
           false))
    
    (ok true)
  )
)

;; read only functions
(define-read-only (get-consumer-info (consumer-id uint))
  (map-get? water-consumers consumer-id)
)

(define-read-only (get-usage-record (consumer-id uint) (period uint))
  (map-get? usage-records {consumer-id: consumer-id, period: period})
)

(define-read-only (get-sector-allocation (sector uint))
  (map-get? sector-allocations sector)
)

(define-read-only (get-optimization-recommendation (recommendation-id uint))
  (map-get? optimization-recommendations recommendation-id)
)

(define-read-only (get-consumer-count)
  (var-get consumer-counter)
)

(define-read-only (get-total-allocated-water)
  (var-get total-allocated-water)
)

(define-read-only (get-system-efficiency)
  (var-get system-efficiency)
)

(define-read-only (is-peak-hours)
  (var-get peak-hours)
)

(define-read-only (is-authorized-controller (controller principal))
  (default-to false (map-get? authorized-controllers controller))
)

(define-read-only (get-allocation-recommendation (consumer-id uint))
  (let (
    (consumer-info (map-get? water-consumers consumer-id))
  )
    (match consumer-info
      consumer-data
        (let (
          (efficiency (get efficiency-rating consumer-data))
          (current-allocation (get current-allocation consumer-data))
          (recommended-allocation (calculate-optimized-allocation consumer-id efficiency))
        )
          (some {
            current: current-allocation,
            recommended: recommended-allocation,
            potential-savings: (if (> current-allocation recommended-allocation)
                                 (- current-allocation recommended-allocation)
                                 u0),
            efficiency-gain: (if (< efficiency EFFICIENCY-THRESHOLD)
                               (- EFFICIENCY-THRESHOLD efficiency)
                               u0)
          })
        )
      none
    )
  )
)

;; private functions
(define-private (calculate-base-allocation (sector uint) (requested uint))
  (let (
    (sector-modifier (if (is-eq sector AGRICULTURE) u110
                     (if (is-eq sector INDUSTRIAL) u90
                     (if (is-eq sector MUNICIPAL) u100
                         u80)))) ;; RESIDENTIAL
  )
    (/ (* requested sector-modifier) u100)
  )
)

(define-private (calculate-efficiency (actual-usage uint) (allocation uint))
  (if (is-eq allocation u0)
    u0
    (let (
      (usage-ratio (/ (* actual-usage u100) allocation))
    )
      (if (<= usage-ratio u100)
        (- u100 usage-ratio) ;; Higher efficiency for lower usage
        u0) ;; Zero efficiency if over-allocated
    )
  )
)

(define-private (calculate-conservation-score
  (actual-usage uint)
  (allocation uint)
  (peak-usage uint))
  (let (
    (base-efficiency (calculate-efficiency actual-usage allocation))
    (peak-penalty (if (> peak-usage (/ allocation u2)) u10 u0))
    (conservation-bonus (if (< actual-usage (/ (* allocation u80) u100)) u20 u0))
  )
    (+ base-efficiency conservation-bonus (- u0 peak-penalty))
  )
)

(define-private (calculate-optimized-allocation (consumer-id uint) (efficiency uint))
  (let (
    (consumer-info (unwrap-panic (map-get? water-consumers consumer-id)))
    (base-allocation (get baseline-allocation consumer-info))
    (efficiency-modifier (if (>= efficiency EFFICIENCY-THRESHOLD) u95
                         (if (>= efficiency u60) u100
                         (if (>= efficiency u40) u110
                             u120))))
  )
    (/ (* base-allocation efficiency-modifier) u100)
  )
)

(define-private (update-sector-allocation (sector uint) (allocation-change uint) (adding bool))
  (let (
    (current-sector (default-to 
      {total-allocation: u0, active-consumers: u0, average-efficiency: u70, priority-level: u3, seasonal-modifier: u100}
      (map-get? sector-allocations sector)))
    (new-total (if adding 
                 (+ (get total-allocation current-sector) allocation-change)
                 (- (get total-allocation current-sector) allocation-change)))
    (new-consumers (if adding
                     (+ (get active-consumers current-sector) u1)
                     (- (get active-consumers current-sector) u1)))
  )
    (map-set sector-allocations sector
      (merge current-sector {
        total-allocation: new-total,
        active-consumers: new-consumers
      })
    )
    (ok true)
  )
)

(define-private (update-sector-allocation-after-optimization (sector uint) (allocation-change int))
  (let (
    (current-sector (unwrap-panic (map-get? sector-allocations sector)))
    (current-total (get total-allocation current-sector))
    (new-total (if (>= allocation-change 0)
                 (+ current-total (to-uint allocation-change))
                 (- current-total (to-uint (- allocation-change)))))
  )
    (map-set sector-allocations sector
      (merge current-sector {total-allocation: new-total})
    )
    (ok true)
  )
)

(define-private (generate-optimization-recommendation (consumer-id uint) (efficiency uint))
  (let (
    (recommendation-id (+ (var-get optimization-counter) u1))
    (current-block u1000)
    (recommendation-type (if (< efficiency u50) "critical-optimization"
                         (if (< efficiency u65) "moderate-optimization"
                             "minor-optimization")))
    (potential-savings (/ (* (- EFFICIENCY-THRESHOLD efficiency) u100) u10))
  )
    (map-set optimization-recommendations recommendation-id {
      consumer-id: consumer-id,
      recommendation-type: recommendation-type,
      potential-savings: potential-savings,
      implementation-cost: (/ potential-savings u5),
      roi-estimate: u300, ;; 300% ROI estimate
      timestamp: current-block,
      status: "pending"
    })
    
    (var-set optimization-counter recommendation-id)
    (ok recommendation-id)
  )
)

