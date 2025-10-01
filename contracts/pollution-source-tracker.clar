;; title: pollution-source-tracker
;; version: 1.0.0
;; summary: Automated identification and reporting of pollution sources in water systems
;; description: Advanced pollution source identification and environmental impact tracking system

;; constants
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-SOURCE-NOT-FOUND (err u101))
(define-constant ERR-INVALID-DATA (err u102))
(define-constant ERR-EVENT-NOT-FOUND (err u103))
(define-constant ERR-ALREADY-RESOLVED (err u104))

(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-POLLUTION-SOURCES u2000)
(define-constant HIGH-RISK-THRESHOLD u80)
(define-constant CRITICAL-IMPACT-LEVEL u90)

;; Pollution types
(define-constant CHEMICAL u1)
(define-constant BIOLOGICAL u2)
(define-constant INDUSTRIAL u3)
(define-constant AGRICULTURAL u4)
(define-constant MUNICIPAL u5)

;; Impact levels
(define-constant LOW-IMPACT u1)
(define-constant MODERATE-IMPACT u2)
(define-constant HIGH-IMPACT u3)
(define-constant SEVERE-IMPACT u4)
(define-constant CRITICAL-IMPACT u5)

;; data vars
(define-data-var source-counter uint u0)
(define-data-var event-counter uint u0)
(define-data-var investigation-counter uint u0)
(define-data-var total-mitigation-cost uint u0)
(define-data-var system-alert-level uint u1)

;; data maps
(define-map pollution-sources
  uint
  {
    reporter: principal,
    location: {latitude: int, longitude: int, altitude: int},
    pollution-type: uint,
    source-category: (string-ascii 50),
    risk-level: uint,
    identified-pollutants: (list 10 (string-ascii 30)),
    discovery-date: uint,
    last-assessment: uint,
    mitigation-status: (string-ascii 30),
    responsible-party: (optional principal),
    active: bool
  }
)

(define-map pollution-events
  uint
  {
    source-id: uint,
    event-type: (string-ascii 50),
    severity-level: uint,
    affected-area: uint, ;; square kilometers
    estimated-damage: uint,
    containment-measures: (string-ascii 200),
    timestamp: uint,
    duration: uint,
    resolved: bool,
    resolution-date: (optional uint)
  }
)

(define-map investigation-reports
  uint
  {
    source-id: uint,
    investigator: principal,
    findings: (string-ascii 500),
    evidence-hash: (string-ascii 64),
    recommended-actions: (string-ascii 300),
    compliance-status: (string-ascii 30),
    investigation-date: uint,
    follow-up-required: bool
  }
)

(define-map mitigation-efforts
  {source-id: uint, effort-id: uint}
  {
    mitigation-type: (string-ascii 50),
    implementation-date: uint,
    estimated-cost: uint,
    effectiveness-rating: uint,
    completion-status: (string-ascii 20),
    environmental-impact: uint,
    monitoring-required: bool
  }
)

(define-map authorized-investigators principal bool)
(define-map authorized-reporters principal bool)

;; public functions
(define-public (report-pollution-source
  (location-lat int)
  (location-lon int)
  (location-alt int)
  (pollution-type uint)
  (source-category (string-ascii 50))
  (pollutants (list 10 (string-ascii 30))))
  (let (
    (source-id (+ (var-get source-counter) u1))
    (current-block u1000)
    (risk-level (calculate-initial-risk-level pollution-type (len pollutants)))
  )
    (asserts! (< (var-get source-counter) MAX-POLLUTION-SOURCES) (err u200))
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-reporters tx-sender)))
              ERR-UNAUTHORIZED)
    (asserts! (and (>= pollution-type u1) (<= pollution-type u5)) ERR-INVALID-DATA)
    
    (map-set pollution-sources source-id {
      reporter: tx-sender,
      location: {latitude: location-lat, longitude: location-lon, altitude: location-alt},
      pollution-type: pollution-type,
      source-category: source-category,
      risk-level: risk-level,
      identified-pollutants: pollutants,
      discovery-date: current-block,
      last-assessment: current-block,
      mitigation-status: "pending",
      responsible-party: none,
      active: true
    })
    
    ;; Update system alert level if high risk
    (if (>= risk-level HIGH-RISK-THRESHOLD)
      (var-set system-alert-level 
        (if (> u3 (var-get system-alert-level)) 
            u3 
            (var-get system-alert-level)))
      true
    )
    
    (var-set source-counter source-id)
    (ok source-id)
  )
)

(define-public (log-pollution-event
  (source-id uint)
  (event-type (string-ascii 50))
  (severity-level uint)
  (affected-area uint)
  (estimated-damage uint)
  (containment-measures (string-ascii 200))
  (duration uint))
  (let (
    (source-info (unwrap! (map-get? pollution-sources source-id) ERR-SOURCE-NOT-FOUND))
    (event-id (+ (var-get event-counter) u1))
    (current-block u1000)
  )
    (asserts! (or (is-eq tx-sender (get reporter source-info))
                  (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-investigators tx-sender)))
              ERR-UNAUTHORIZED)
    (asserts! (and (>= severity-level u1) (<= severity-level u5)) ERR-INVALID-DATA)
    (asserts! (get active source-info) (err u201))
    
    (map-set pollution-events event-id {
      source-id: source-id,
      event-type: event-type,
      severity-level: severity-level,
      affected-area: affected-area,
      estimated-damage: estimated-damage,
      containment-measures: containment-measures,
      timestamp: current-block,
      duration: duration,
      resolved: false,
      resolution-date: none
    })
    
    ;; Update source risk level based on severity
    (unwrap-panic (update-source-risk-level source-id severity-level))
    
    ;; Update system alert level for critical events
    (if (>= severity-level CRITICAL-IMPACT-LEVEL)
      (var-set system-alert-level u5)
      true
    )
    
    (var-set event-counter event-id)
    (ok event-id)
  )
)

(define-public (conduct-investigation
  (source-id uint)
  (findings (string-ascii 500))
  (evidence-hash (string-ascii 64))
  (recommended-actions (string-ascii 300))
  (compliance-status (string-ascii 30)))
  (let (
    (source-info (unwrap! (map-get? pollution-sources source-id) ERR-SOURCE-NOT-FOUND))
    (investigation-id (+ (var-get investigation-counter) u1))
    (current-block u1000)
    (follow-up-needed (determine-follow-up-requirement compliance-status))
  )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-investigators tx-sender)))
              ERR-UNAUTHORIZED)
    (asserts! (get active source-info) (err u201))
    
    (map-set investigation-reports investigation-id {
      source-id: source-id,
      investigator: tx-sender,
      findings: findings,
      evidence-hash: evidence-hash,
      recommended-actions: recommended-actions,
      compliance-status: compliance-status,
      investigation-date: current-block,
      follow-up-required: follow-up-needed
    })
    
    ;; Update source last assessment date
    (map-set pollution-sources source-id
      (merge source-info {last-assessment: current-block})
    )
    
    (var-set investigation-counter investigation-id)
    (ok investigation-id)
  )
)

(define-public (implement-mitigation
  (source-id uint)
  (effort-id uint)
  (mitigation-type (string-ascii 50))
  (estimated-cost uint)
  (effectiveness-rating uint)
  (environmental-impact uint))
  (let (
    (source-info (unwrap! (map-get? pollution-sources source-id) ERR-SOURCE-NOT-FOUND))
    (current-block u1000)
  )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-investigators tx-sender))
                  (match (get responsible-party source-info)
                    party (is-eq tx-sender party)
                    false))
              ERR-UNAUTHORIZED)
    (asserts! (and (>= effectiveness-rating u1) (<= effectiveness-rating u100)) ERR-INVALID-DATA)
    (asserts! (and (>= environmental-impact u1) (<= environmental-impact u5)) ERR-INVALID-DATA)
    
    (map-set mitigation-efforts 
      {source-id: source-id, effort-id: effort-id}
      {
        mitigation-type: mitigation-type,
        implementation-date: current-block,
        estimated-cost: estimated-cost,
        effectiveness-rating: effectiveness-rating,
        completion-status: "in-progress",
        environmental-impact: environmental-impact,
        monitoring-required: (>= environmental-impact u3)
      }
    )
    
    ;; Update total mitigation cost
    (var-set total-mitigation-cost (+ (var-get total-mitigation-cost) estimated-cost))
    
    ;; Update source mitigation status
    (map-set pollution-sources source-id
      (merge source-info {mitigation-status: "in-progress"})
    )
    
    (ok true)
  )
)

(define-public (resolve-pollution-event (event-id uint))
  (let (
    (event-info (unwrap! (map-get? pollution-events event-id) ERR-EVENT-NOT-FOUND))
    (current-block u1000)
  )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-investigators tx-sender)))
              ERR-UNAUTHORIZED)
    (asserts! (not (get resolved event-info)) ERR-ALREADY-RESOLVED)
    
    (map-set pollution-events event-id
      (merge event-info {
        resolved: true,
        resolution-date: (some current-block)
      })
    )
    
    ;; Potentially lower system alert level
    (unwrap-panic (reassess-system-alert-level))
    
    (ok true)
  )
)

(define-public (assign-responsibility (source-id uint) (responsible-party principal))
  (let (
    (source-info (unwrap! (map-get? pollution-sources source-id) ERR-SOURCE-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-investigators tx-sender)))
              ERR-UNAUTHORIZED)
    
    (map-set pollution-sources source-id
      (merge source-info {responsible-party: (some responsible-party)})
    )
    (ok true)
  )
)

(define-public (authorize-investigator (investigator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set authorized-investigators investigator true)
    (ok true)
  )
)

(define-public (authorize-reporter (reporter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set authorized-reporters reporter true)
    (ok true)
  )
)

(define-public (revoke-investigator-authorization (investigator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-delete authorized-investigators investigator)
    (ok true)
  )
)

(define-public (update-mitigation-status
  (source-id uint)
  (effort-id uint)
  (completion-status (string-ascii 20)))
  (let (
    (mitigation-info (unwrap! (map-get? mitigation-efforts 
                                       {source-id: source-id, effort-id: effort-id})
                              (err u202)))
  )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-investigators tx-sender)))
              ERR-UNAUTHORIZED)
    
    (map-set mitigation-efforts 
      {source-id: source-id, effort-id: effort-id}
      (merge mitigation-info {completion-status: completion-status})
    )
    
    ;; Update source mitigation status if completed
    (if (is-eq completion-status "completed")
      (unwrap-panic (update-source-mitigation-status source-id))
      true
    )
    
    (ok true)
  )
)

;; read only functions
(define-read-only (get-pollution-source (source-id uint))
  (map-get? pollution-sources source-id)
)

(define-read-only (get-pollution-event (event-id uint))
  (map-get? pollution-events event-id)
)

(define-read-only (get-investigation-report (investigation-id uint))
  (map-get? investigation-reports investigation-id)
)

(define-read-only (get-mitigation-effort (source-id uint) (effort-id uint))
  (map-get? mitigation-efforts {source-id: source-id, effort-id: effort-id})
)

(define-read-only (get-source-count)
  (var-get source-counter)
)

(define-read-only (get-event-count)
  (var-get event-counter)
)

(define-read-only (get-investigation-count)
  (var-get investigation-counter)
)

(define-read-only (get-system-alert-level)
  (var-get system-alert-level)
)

(define-read-only (get-total-mitigation-cost)
  (var-get total-mitigation-cost)
)

(define-read-only (is-authorized-investigator (investigator principal))
  (default-to false (map-get? authorized-investigators investigator))
)

(define-read-only (is-authorized-reporter (reporter principal))
  (default-to false (map-get? authorized-reporters reporter))
)

(define-read-only (get-pollution-summary (source-id uint))
  (let (
    (source-info (map-get? pollution-sources source-id))
  )
    (match source-info
      source-data
        (some {
          location: (get location source-data),
          pollution-type: (get pollution-type source-data),
          risk-level: (get risk-level source-data),
          mitigation-status: (get mitigation-status source-data),
          pollutant-count: (len (get identified-pollutants source-data)),
          days-since-discovery: (- u1000 (get discovery-date source-data))
        })
      none
    )
  )
)

;; private functions
(define-private (calculate-initial-risk-level (pollution-type uint) (pollutant-count uint))
  (let (
    (base-risk (if (is-eq pollution-type CHEMICAL) u60
                (if (is-eq pollution-type INDUSTRIAL) u70
                (if (is-eq pollution-type BIOLOGICAL) u50
                (if (is-eq pollution-type AGRICULTURAL) u40
                    u30))))) ;; MUNICIPAL
    (pollutant-multiplier (+ u10 (* pollutant-count u5)))
  )
    (if (< (+ base-risk pollutant-multiplier) u100) 
        (+ base-risk pollutant-multiplier) 
        u100)
  )
)

(define-private (update-source-risk-level (source-id uint) (event-severity uint))
  (let (
    (source-info (unwrap-panic (map-get? pollution-sources source-id)))
    (current-risk (get risk-level source-info))
    (severity-impact (+ u10 (* event-severity u5)))
    (new-risk (if (< (+ current-risk severity-impact) u100)
                 (+ current-risk severity-impact)
                 u100))
  )
    (map-set pollution-sources source-id
      (merge source-info {risk-level: new-risk})
    )
    (ok true)
  )
)

(define-private (determine-follow-up-requirement (compliance-status (string-ascii 30)))
  (or (is-eq compliance-status "non-compliant")
      (is-eq compliance-status "partial-compliance")
      (is-eq compliance-status "under-review"))
)

(define-private (reassess-system-alert-level)
  (begin
    ;; This is a simplified reassessment
    ;; In a real system, this would analyze all active events
    (var-set system-alert-level u2)
    (ok true)
  )
)

(define-private (update-source-mitigation-status (source-id uint))
  (let (
    (source-info (unwrap-panic (map-get? pollution-sources source-id)))
  )
    (map-set pollution-sources source-id
      (merge source-info {mitigation-status: "completed"})
    )
    (ok true)
  )
)

