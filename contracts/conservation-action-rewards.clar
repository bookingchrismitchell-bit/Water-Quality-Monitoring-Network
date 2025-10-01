;; title: conservation-action-rewards
;; version: 1.0.0
;; summary: Token incentives for water conservation efforts and pollution prevention initiatives
;; description: Comprehensive reward system for environmental conservation activities

;; constants
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-PARTICIPANT-NOT-FOUND (err u101))
(define-constant ERR-INSUFFICIENT-BALANCE (err u102))
(define-constant ERR-INVALID-ACTION (err u103))
(define-constant ERR-REWARD-NOT-FOUND (err u104))
(define-constant ERR-ALREADY-CLAIMED (err u105))

(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-PARTICIPANTS u10000)
(define-constant BASE-REWARD-AMOUNT u100)
(define-constant CONSERVATION-MULTIPLIER u150)
(define-constant PREVENTION-MULTIPLIER u200)

;; Conservation action types
(define-constant WATER-CONSERVATION u1)
(define-constant POLLUTION-PREVENTION u2)
(define-constant ECOSYSTEM-RESTORATION u3)
(define-constant EDUCATION-OUTREACH u4)
(define-constant MONITORING-PARTICIPATION u5)

;; Achievement levels
(define-constant BRONZE-LEVEL u1)
(define-constant SILVER-LEVEL u2)
(define-constant GOLD-LEVEL u3)
(define-constant PLATINUM-LEVEL u4)
(define-constant DIAMOND-LEVEL u5)

;; data vars
(define-data-var participant-counter uint u0)
(define-data-var action-counter uint u0)
(define-data-var total-tokens-distributed uint u0)
(define-data-var total-conservation-impact uint u0)
(define-data-var reward-pool uint u1000000) ;; 1M tokens initially
(define-data-var current-season uint u1)

;; data maps
(define-map participants
  principal
  {
    participant-id: uint,
    registration-date: uint,
    total-tokens-earned: uint,
    conservation-score: uint,
    achievement-level: uint,
    last-activity: uint,
    total-actions: uint,
    reputation-score: uint,
    active: bool
  }
)

(define-map conservation-actions
  uint
  {
    participant: principal,
    action-type: uint,
    description: (string-ascii 200),
    impact-measurement: uint,
    verification-status: (string-ascii 20),
    reward-amount: uint,
    timestamp: uint,
    location: {latitude: int, longitude: int},
    evidence-hash: (optional (string-ascii 64)),
    claimed: bool
  }
)

(define-map seasonal-leaderboard
  {season: uint, rank: uint}
  {
    participant: principal,
    seasonal-score: uint,
    seasonal-actions: uint,
    bonus-multiplier: uint
  }
)

(define-map achievements
  {participant: principal, achievement-type: (string-ascii 50)}
  {
    achievement-date: uint,
    milestone-value: uint,
    reward-tokens: uint,
    verified: bool
  }
)

(define-map reward-challenges
  uint
  {
    challenge-name: (string-ascii 100),
    challenge-description: (string-ascii 300),
    target-metric: uint,
    reward-pool-allocation: uint,
    start-date: uint,
    end-date: uint,
    participants-count: uint,
    active: bool
  }
)

(define-map authorized-verifiers principal bool)

;; public functions
(define-public (register-participant)
  (let (
    (participant-id (+ (var-get participant-counter) u1))
    (current-block u1000)
  )
    (asserts! (< (var-get participant-counter) MAX-PARTICIPANTS) (err u200))
    (asserts! (is-none (map-get? participants tx-sender)) (err u201))
    
    (map-set participants tx-sender {
      participant-id: participant-id,
      registration-date: current-block,
      total-tokens-earned: u0,
      conservation-score: u0,
      achievement-level: BRONZE-LEVEL,
      last-activity: current-block,
      total-actions: u0,
      reputation-score: u100,
      active: true
    })
    
    (var-set participant-counter participant-id)
    (ok participant-id)
  )
)

(define-public (record-conservation-action
  (action-type uint)
  (description (string-ascii 200))
  (impact-measurement uint)
  (location-lat int)
  (location-lon int)
  (evidence-hash (optional (string-ascii 64))))
  (let (
    (participant-info (unwrap! (map-get? participants tx-sender) ERR-PARTICIPANT-NOT-FOUND))
    (action-id (+ (var-get action-counter) u1))
    (current-block u1000)
    (base-reward (calculate-action-reward action-type impact-measurement))
  )
    (asserts! (and (>= action-type u1) (<= action-type u5)) ERR-INVALID-ACTION)
    (asserts! (> impact-measurement u0) ERR-INVALID-ACTION)
    (asserts! (get active participant-info) (err u202))
    
    (map-set conservation-actions action-id {
      participant: tx-sender,
      action-type: action-type,
      description: description,
      impact-measurement: impact-measurement,
      verification-status: "pending",
      reward-amount: base-reward,
      timestamp: current-block,
      location: {latitude: location-lat, longitude: location-lon},
      evidence-hash: evidence-hash,
      claimed: false
    })
    
    ;; Update participant stats
    (map-set participants tx-sender
      (merge participant-info {
        last-activity: current-block,
        total-actions: (+ (get total-actions participant-info) u1)
      })
    )
    
    (var-set action-counter action-id)
    (var-set total-conservation-impact (+ (var-get total-conservation-impact) impact-measurement))
    (ok action-id)
  )
)

(define-public (verify-action (action-id uint) (approved bool))
  (let (
    (action-info (unwrap! (map-get? conservation-actions action-id) (err u203)))
    (participant-info (unwrap! (map-get? participants (get participant action-info)) ERR-PARTICIPANT-NOT-FOUND))
  )
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (map-get? authorized-verifiers tx-sender)))
              ERR-UNAUTHORIZED)
    (asserts! (is-eq (get verification-status action-info) "pending") (err u204))
    
    (map-set conservation-actions action-id
      (merge action-info {
        verification-status: (if approved "verified" "rejected")
      })
    )
    
    ;; If approved, update conservation score and check for achievements
    (if approved
      (begin
        (unwrap-panic (update-conservation-score 
               (get participant action-info) 
               (get impact-measurement action-info)
               (get action-type action-info)))
        (unwrap-panic (check-achievements (get participant action-info)))
        (ok true)
      )
      (ok false)
    )
  )
)

(define-public (claim-reward (action-id uint))
  (let (
    (action-info (unwrap! (map-get? conservation-actions action-id) (err u203)))
    (participant-info (unwrap! (map-get? participants tx-sender) ERR-PARTICIPANT-NOT-FOUND))
    (reward-amount (get reward-amount action-info))
  )
    (asserts! (is-eq tx-sender (get participant action-info)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get verification-status action-info) "verified") (err u205))
    (asserts! (not (get claimed action-info)) ERR-ALREADY-CLAIMED)
    (asserts! (<= reward-amount (var-get reward-pool)) ERR-INSUFFICIENT-BALANCE)
    
    ;; Mark as claimed
    (map-set conservation-actions action-id
      (merge action-info {claimed: true})
    )
    
    ;; Update participant tokens
    (map-set participants tx-sender
      (merge participant-info {
        total-tokens-earned: (+ (get total-tokens-earned participant-info) reward-amount)
      })
    )
    
    ;; Update system totals
    (var-set total-tokens-distributed (+ (var-get total-tokens-distributed) reward-amount))
    (var-set reward-pool (- (var-get reward-pool) reward-amount))
    
    (ok reward-amount)
  )
)

(define-public (create-challenge
  (challenge-name (string-ascii 100))
  (challenge-description (string-ascii 300))
  (target-metric uint)
  (reward-allocation uint)
  (duration-blocks uint))
  (let (
    (challenge-id (+ (var-get action-counter) u1000000)) ;; Offset to avoid conflicts
    (current-block u1000)
    (end-block (+ current-block duration-blocks))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (<= reward-allocation (var-get reward-pool)) ERR-INSUFFICIENT-BALANCE)
    
    (map-set reward-challenges challenge-id {
      challenge-name: challenge-name,
      challenge-description: challenge-description,
      target-metric: target-metric,
      reward-pool-allocation: reward-allocation,
      start-date: current-block,
      end-date: end-block,
      participants-count: u0,
      active: true
    })
    
    (var-set reward-pool (- (var-get reward-pool) reward-allocation))
    (ok challenge-id)
  )
)

(define-public (update-seasonal-leaderboard)
  (let (
    (participant-info (unwrap! (map-get? participants tx-sender) ERR-PARTICIPANT-NOT-FOUND))
    (season-num (var-get current-season))
    (seasonal-score (get conservation-score participant-info))
  )
    (asserts! (get active participant-info) (err u202))
    
    ;; This is a simplified leaderboard update
    ;; In practice, this would calculate rankings across all participants
    (map-set seasonal-leaderboard 
      {season: season-num, rank: u1}
      {
        participant: tx-sender,
        seasonal-score: seasonal-score,
        seasonal-actions: (get total-actions participant-info),
        bonus-multiplier: u100
      }
    )
    
    (ok true)
  )
)

(define-public (authorize-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set authorized-verifiers verifier true)
    (ok true)
  )
)

(define-public (revoke-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-delete authorized-verifiers verifier)
    (ok true)
  )
)

(define-public (add-to-reward-pool (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set reward-pool (+ (var-get reward-pool) amount))
    (ok true)
  )
)

(define-public (advance-season)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set current-season (+ (var-get current-season) u1))
    (ok true)
  )
)

;; read only functions
(define-read-only (get-participant-info (participant principal))
  (map-get? participants participant)
)

(define-read-only (get-action-info (action-id uint))
  (map-get? conservation-actions action-id)
)

(define-read-only (get-challenge-info (challenge-id uint))
  (map-get? reward-challenges challenge-id)
)

(define-read-only (get-achievement (participant principal) (achievement-type (string-ascii 50)))
  (map-get? achievements {participant: participant, achievement-type: achievement-type})
)

(define-read-only (get-leaderboard-entry (season uint) (rank uint))
  (map-get? seasonal-leaderboard {season: season, rank: rank})
)

(define-read-only (get-participant-count)
  (var-get participant-counter)
)

(define-read-only (get-total-actions)
  (var-get action-counter)
)

(define-read-only (get-total-tokens-distributed)
  (var-get total-tokens-distributed)
)

(define-read-only (get-reward-pool-balance)
  (var-get reward-pool)
)

(define-read-only (get-current-season)
  (var-get current-season)
)

(define-read-only (get-total-conservation-impact)
  (var-get total-conservation-impact)
)

(define-read-only (is-authorized-verifier (verifier principal))
  (default-to false (map-get? authorized-verifiers verifier))
)

(define-read-only (get-participant-rewards-summary (participant principal))
  (let (
    (participant-info (map-get? participants participant))
  )
    (match participant-info
      data
        (some {
          total-tokens: (get total-tokens-earned data),
          conservation-score: (get conservation-score data),
          achievement-level: (get achievement-level data),
          total-actions: (get total-actions data),
          reputation: (get reputation-score data),
          days-since-registration: (- u1000 (get registration-date data))
        })
      none
    )
  )
)

;; private functions
(define-private (calculate-action-reward (action-type uint) (impact-measurement uint))
  (let (
    (base-reward BASE-REWARD-AMOUNT)
    (type-multiplier (if (is-eq action-type WATER-CONSERVATION) CONSERVATION-MULTIPLIER
                     (if (is-eq action-type POLLUTION-PREVENTION) PREVENTION-MULTIPLIER
                     (if (is-eq action-type ECOSYSTEM-RESTORATION) u180
                     (if (is-eq action-type EDUCATION-OUTREACH) u120
                         u110))))) ;; MONITORING-PARTICIPATION
    (impact-bonus (/ impact-measurement u10))
  )
    (+ (/ (* base-reward type-multiplier) u100) impact-bonus)
  )
)

(define-private (update-conservation-score (participant principal) (impact uint) (action-type uint))
  (let (
    (participant-info (unwrap-panic (map-get? participants participant)))
    (current-score (get conservation-score participant-info))
    (score-increment (calculate-score-increment impact action-type))
    (new-score (+ current-score score-increment))
  )
    (map-set participants participant
      (merge participant-info {
        conservation-score: new-score,
        achievement-level: (calculate-achievement-level new-score)
      })
    )
    (ok true)
  )
)

(define-private (calculate-score-increment (impact uint) (action-type uint))
  (let (
    (base-score impact)
    (type-bonus (if (is-eq action-type POLLUTION-PREVENTION) u50
                 (if (is-eq action-type ECOSYSTEM-RESTORATION) u40
                 (if (is-eq action-type WATER-CONSERVATION) u30
                     u20))))
  )
    (+ base-score type-bonus)
  )
)

(define-private (calculate-achievement-level (conservation-score uint))
  (if (>= conservation-score u10000) DIAMOND-LEVEL
  (if (>= conservation-score u5000) PLATINUM-LEVEL
  (if (>= conservation-score u2000) GOLD-LEVEL
  (if (>= conservation-score u500) SILVER-LEVEL
      BRONZE-LEVEL))))
)

(define-private (check-achievements (participant principal))
  (let (
    (participant-info (unwrap-panic (map-get? participants participant)))
    (total-actions (get total-actions participant-info))
    (conservation-score (get conservation-score participant-info))
  )
    ;; Check for action milestone achievements
    (if (is-eq total-actions u10)
      (unwrap-panic (award-achievement participant "first-ten-actions" u200))
      true
    )
    
    (if (is-eq total-actions u50)
      (unwrap-panic (award-achievement participant "fifty-actions" u1000))
      true
    )
    
    ;; Check for score milestone achievements
    (if (>= conservation-score u1000)
      (unwrap-panic (award-achievement participant "conservation-champion" u2000))
      true
    )
    
    (ok true)
  )
)

(define-private (award-achievement 
  (participant principal) 
  (achievement-type (string-ascii 50)) 
  (reward-tokens uint))
  (let (
    (current-block u1000)
  )
    (map-set achievements 
      {participant: participant, achievement-type: achievement-type}
      {
        achievement-date: current-block,
        milestone-value: u1,
        reward-tokens: reward-tokens,
        verified: true
      }
    )
    (ok true)
  )
)

