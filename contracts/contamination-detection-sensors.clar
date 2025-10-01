;; title: contamination-detection-sensors
;; version: 1.0.0
;; summary: Real-time water quality sensors detecting chemical, biological, and physical pollutants
;; description: Smart contract for managing water quality monitoring sensors and contamination detection

;; constants
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-SENSOR-NOT-FOUND (err u101))
(define-constant ERR-INVALID-READING (err u102))
(define-constant ERR-ALERT-ALREADY-EXISTS (err u103))
(define-constant ERR-THRESHOLD-EXCEEDED (err u104))

(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-SENSORS u1000)
(define-constant CONTAMINATION-THRESHOLD u75) ;; parts per million
(define-constant PH-MIN u65) ;; pH 6.5
(define-constant PH-MAX u85) ;; pH 8.5

;; data vars
(define-data-var sensor-counter uint u0)
(define-data-var alert-counter uint u0)
(define-data-var system-status bool true)
(define-data-var maintenance-mode bool false)

;; data maps
(define-map sensors
  uint
  {
    owner: principal,
    location: {latitude: int, longitude: int},
    sensor-type: (string-ascii 50),
    status: bool,
    last-reading: uint,
    installation-date: uint,
    calibration-date: uint
  }
)

(define-map sensor-readings
  {sensor-id: uint, timestamp: uint}
  {
    ph-level: uint,
    dissolved-oxygen: uint,
    turbidity: uint,
    temperature: uint,
    chemical-concentration: uint,
    bacterial-count: uint,
    heavy-metals: uint
  }
)

(define-map contamination-alerts
  uint
  {
    sensor-id: uint,
    alert-type: (string-ascii 50),
    severity: uint,
    timestamp: uint,
    resolved: bool,
    readings: {ph: uint, oxygen: uint, chemicals: uint, bacteria: uint}
  }
)

(define-map authorized-operators principal bool)

;; public functions
(define-public (register-sensor 
  (location-lat int) 
  (location-lon int) 
  (sensor-type (string-ascii 50)))
  (let (
    (sensor-id (+ (var-get sensor-counter) u1))
    (current-block u1000)
  )
    (asserts! (< (var-get sensor-counter) MAX-SENSORS) (err u200))
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) 
                  (default-to false (map-get? authorized-operators tx-sender))) 
              ERR-UNAUTHORIZED)
    
    (map-set sensors sensor-id {
      owner: tx-sender,
      location: {latitude: location-lat, longitude: location-lon},
      sensor-type: sensor-type,
      status: true,
      last-reading: u0,
      installation-date: current-block,
      calibration-date: current-block
    })
    
    (var-set sensor-counter sensor-id)
    (ok sensor-id)
  )
)

(define-public (submit-reading
  (sensor-id uint)
  (ph-level uint)
  (dissolved-oxygen uint)
  (turbidity uint)
  (temperature uint)
  (chemical-concentration uint)
  (bacterial-count uint)
  (heavy-metals uint))
  (let (
    (sensor-info (unwrap! (map-get? sensors sensor-id) ERR-SENSOR-NOT-FOUND))
    (current-block u1000)
  )
    (asserts! (or (is-eq tx-sender (get owner sensor-info))
                  (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-operators tx-sender)))
              ERR-UNAUTHORIZED)
    (asserts! (get status sensor-info) (err u105))
    (asserts! (not (var-get maintenance-mode)) (err u106))
    
    ;; Validate reading ranges
    (asserts! (and (>= ph-level u0) (<= ph-level u140)) ERR-INVALID-READING)
    (asserts! (<= dissolved-oxygen u100) ERR-INVALID-READING)
    (asserts! (<= temperature u500) ERR-INVALID-READING)
    
    ;; Store the reading
    (map-set sensor-readings 
      {sensor-id: sensor-id, timestamp: current-block}
      {
        ph-level: ph-level,
        dissolved-oxygen: dissolved-oxygen,
        turbidity: turbidity,
        temperature: temperature,
        chemical-concentration: chemical-concentration,
        bacterial-count: bacterial-count,
        heavy-metals: heavy-metals
      }
    )
    
    ;; Update sensor last reading
    (map-set sensors sensor-id 
      (merge sensor-info {last-reading: current-block})
    )
    
    ;; Check for contamination and trigger alerts
    (unwrap-panic (check-contamination-levels sensor-id ph-level dissolved-oxygen 
                                      chemical-concentration bacterial-count))
    
    (ok true)
  )
)

(define-public (trigger-alert
  (sensor-id uint)
  (alert-type (string-ascii 50))
  (severity uint))
  (let (
    (sensor-info (unwrap! (map-get? sensors sensor-id) ERR-SENSOR-NOT-FOUND))
    (alert-id (+ (var-get alert-counter) u1))
    (current-block u1000)
    (latest-reading (get-latest-reading sensor-id))
  )
    (asserts! (or (is-eq tx-sender (get owner sensor-info))
                  (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-operators tx-sender)))
              ERR-UNAUTHORIZED)
    (asserts! (and (>= severity u1) (<= severity u5)) (err u107))
    
    (map-set contamination-alerts alert-id {
      sensor-id: sensor-id,
      alert-type: alert-type,
      severity: severity,
      timestamp: current-block,
      resolved: false,
      readings: (default-to {ph: u0, oxygen: u0, chemicals: u0, bacteria: u0} latest-reading)
    })
    
    (var-set alert-counter alert-id)
    (ok alert-id)
  )
)

(define-public (resolve-alert (alert-id uint))
  (let (
    (alert-info (unwrap! (map-get? contamination-alerts alert-id) (err u108)))
  )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-operators tx-sender)))
              ERR-UNAUTHORIZED)
    (asserts! (not (get resolved alert-info)) (err u109))
    
    (map-set contamination-alerts alert-id 
      (merge alert-info {resolved: true})
    )
    (ok true)
  )
)

(define-public (update-sensor-status (sensor-id uint) (status bool))
  (let (
    (sensor-info (unwrap! (map-get? sensors sensor-id) ERR-SENSOR-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender (get owner sensor-info))
                  (is-eq tx-sender CONTRACT-OWNER))
              ERR-UNAUTHORIZED)
    
    (map-set sensors sensor-id 
      (merge sensor-info {status: status})
    )
    (ok true)
  )
)

(define-public (authorize-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set authorized-operators operator true)
    (ok true)
  )
)

(define-public (revoke-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-delete authorized-operators operator)
    (ok true)
  )
)

(define-public (set-maintenance-mode (enabled bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set maintenance-mode enabled)
    (ok true)
  )
)

;; read only functions
(define-read-only (get-sensor-info (sensor-id uint))
  (map-get? sensors sensor-id)
)

(define-read-only (get-sensor-reading (sensor-id uint) (timestamp uint))
  (map-get? sensor-readings {sensor-id: sensor-id, timestamp: timestamp})
)

(define-read-only (get-alert-info (alert-id uint))
  (map-get? contamination-alerts alert-id)
)

(define-read-only (get-sensor-count)
  (var-get sensor-counter)
)

(define-read-only (get-alert-count)
  (var-get alert-counter)
)

(define-read-only (is-authorized-operator (operator principal))
  (default-to false (map-get? authorized-operators operator))
)

(define-read-only (is-maintenance-mode)
  (var-get maintenance-mode)
)

(define-read-only (get-system-status)
  (var-get system-status)
)

;; private functions
(define-private (check-contamination-levels
  (sensor-id uint)
  (ph-level uint)
  (dissolved-oxygen uint)
  (chemical-concentration uint)
  (bacterial-count uint))
  (begin
    ;; Check pH levels
    (if (or (< ph-level PH-MIN) (> ph-level PH-MAX))
      (unwrap-panic (trigger-alert sensor-id "pH-imbalance" u3))
      u0
    )
    
    ;; Check chemical contamination
    (if (> chemical-concentration CONTAMINATION-THRESHOLD)
      (unwrap-panic (trigger-alert sensor-id "chemical-contamination" u4))
      u0
    )
    
    ;; Check dissolved oxygen (low oxygen indicates pollution)
    (if (< dissolved-oxygen u50)
      (unwrap-panic (trigger-alert sensor-id "low-oxygen" u3))
      u0
    )
    
    ;; Check bacterial contamination
    (if (> bacterial-count u100)
      (unwrap-panic (trigger-alert sensor-id "bacterial-contamination" u5))
      u0
    )
    
    (ok true)
  )
)

(define-private (get-latest-reading (sensor-id uint))
  (let (
    (sensor-info (map-get? sensors sensor-id))
  )
    (match sensor-info
      sensor-data
        (let (
          (last-timestamp (get last-reading sensor-data))
          (reading (map-get? sensor-readings {sensor-id: sensor-id, timestamp: last-timestamp}))
        )
          (match reading
            reading-data
              (some {
                ph: (get ph-level reading-data),
                oxygen: (get dissolved-oxygen reading-data),
                chemicals: (get chemical-concentration reading-data),
                bacteria: (get bacterial-count reading-data)
              })
            none
          )
        )
      none
    )
  )
)

