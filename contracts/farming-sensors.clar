;; Smart Farming Sensors Network Contract
;; Blockchain-enabled IoT sensor network for agricultural data management

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-sensor (err u104))
(define-constant err-sensor-inactive (err u105))
(define-constant err-invalid-data (err u106))
(define-constant err-invalid-coordinates (err u107))
(define-constant err-transfer-failed (err u108))
(define-constant err-operator-exists (err u109))
(define-constant err-not-operator (err u110))

;; Data Variables
(define-data-var sensor-counter uint u0)
(define-data-var reading-counter uint u0)
(define-data-var total-farms uint u0)

;; Data Maps

;; Sensor Registry
(define-map sensors
  { sensor-id: uint }
  {
    owner: principal,
    device-type: (string-ascii 50),
    latitude: int,
    longitude: int,
    farm-id: uint,
    is-active: bool,
    calibration-date: uint,
    installation-block: uint,
    last-maintenance: uint
  }
)

;; Sensor Readings
(define-map sensor-readings
  { reading-id: uint }
  {
    sensor-id: uint,
    timestamp: uint,
    temperature: int,
    humidity: uint,
    soil-moisture: uint,
    soil-ph: uint,
    nitrogen-level: uint,
    phosphorus-level: uint,
    potassium-level: uint,
    light-intensity: uint,
    battery-level: uint,
    sequence-number: uint
  }
)

;; Farm Registry
(define-map farms
  { farm-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    total-sensors: uint,
    active-sensors: uint,
    registration-block: uint,
    total-area-hectares: uint
  }
)

;; Authorized Operators
(define-map farm-operators
  { farm-id: uint, operator: principal }
  { authorized: bool, added-at: uint }
)

;; Sensor to Latest Reading
(define-map sensor-latest-reading
  { sensor-id: uint }
  { reading-id: uint, timestamp: uint }
)

;; Sensor Statistics
(define-map sensor-stats
  { sensor-id: uint }
  {
    total-readings: uint,
    first-reading-block: uint,
    last-reading-block: uint,
    average-temperature: int,
    average-humidity: uint
  }
)

;; Farm Statistics
(define-map farm-stats
  { farm-id: uint }
  {
    total-readings: uint,
    last-reading-timestamp: uint
  }
)

;; Private Functions

(define-private (is-valid-coordinates (lat int) (lon int))
  (and
    (and (>= lat -90000000) (<= lat 90000000))
    (and (>= lon -180000000) (<= lon 180000000))
  )
)

(define-private (is-valid-percentage (value uint))
  (<= value u100)
)

(define-private (is-valid-ph (ph uint))
  (and (>= ph u0) (<= ph u1400))
)

(define-private (update-sensor-statistics (sensor-id uint) (temp int) (humidity uint) (current-block uint))
  (let (
    (current-stats (default-to
      { total-readings: u0, first-reading-block: current-block, last-reading-block: current-block, average-temperature: 0, average-humidity: u0 }
      (map-get? sensor-stats { sensor-id: sensor-id })
    ))
    (new-total (+ (get total-readings current-stats) u1))
  )
    (map-set sensor-stats
      { sensor-id: sensor-id }
      {
        total-readings: new-total,
        first-reading-block: (get first-reading-block current-stats),
        last-reading-block: current-block,
        average-temperature: (/ (+ (* (get average-temperature current-stats) (to-int (get total-readings current-stats))) temp) (to-int new-total)),
        average-humidity: (/ (+ (* (get average-humidity current-stats) (get total-readings current-stats)) humidity) new-total)
      }
    )
    true
  )
)

;; Public Functions

;; Farm Management
(define-public (register-farm (name (string-ascii 100)) (area-hectares uint))
  (let (
    (new-farm-id (+ (var-get total-farms) u1))
  )
    (asserts! (> (len name) u0) err-invalid-data)
    (map-set farms
      { farm-id: new-farm-id }
      {
        owner: tx-sender,
        name: name,
        total-sensors: u0,
        active-sensors: u0,
        registration-block: stacks-block-height,
        total-area-hectares: area-hectares
      }
    )
    (var-set total-farms new-farm-id)
    (ok new-farm-id)
  )
)

(define-public (add-farm-operator (farm-id uint) (operator principal))
  (let (
    (farm (unwrap! (map-get? farms { farm-id: farm-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get owner farm)) err-unauthorized)
    (asserts! (is-none (map-get? farm-operators { farm-id: farm-id, operator: operator })) err-operator-exists)
    (map-set farm-operators
      { farm-id: farm-id, operator: operator }
      { authorized: true, added-at: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (remove-farm-operator (farm-id uint) (operator principal))
  (let (
    (farm (unwrap! (map-get? farms { farm-id: farm-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get owner farm)) err-unauthorized)
    (map-delete farm-operators { farm-id: farm-id, operator: operator })
    (ok true)
  )
)

;; Sensor Management
(define-public (register-sensor (farm-id uint) (device-type (string-ascii 50)) (lat int) (lon int))
  (let (
    (farm (unwrap! (map-get? farms { farm-id: farm-id }) err-not-found))
    (new-sensor-id (+ (var-get sensor-counter) u1))
  )
    (asserts! (is-eq tx-sender (get owner farm)) err-unauthorized)
    (asserts! (is-valid-coordinates lat lon) err-invalid-coordinates)
    (asserts! (> (len device-type) u0) err-invalid-data)
    
    (map-set sensors
      { sensor-id: new-sensor-id }
      {
        owner: tx-sender,
        device-type: device-type,
        latitude: lat,
        longitude: lon,
        farm-id: farm-id,
        is-active: true,
        calibration-date: stacks-block-height,
        installation-block: stacks-block-height,
        last-maintenance: stacks-block-height
      }
    )
    
    (map-set farms
      { farm-id: farm-id }
      (merge farm { total-sensors: (+ (get total-sensors farm) u1), active-sensors: (+ (get active-sensors farm) u1) })
    )
    
    (var-set sensor-counter new-sensor-id)
    (ok new-sensor-id)
  )
)

(define-public (deactivate-sensor (sensor-id uint))
  (let (
    (sensor (unwrap! (map-get? sensors { sensor-id: sensor-id }) err-not-found))
    (farm (unwrap! (map-get? farms { farm-id: (get farm-id sensor) }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get owner sensor)) err-unauthorized)
    (asserts! (get is-active sensor) err-sensor-inactive)
    
    (map-set sensors
      { sensor-id: sensor-id }
      (merge sensor { is-active: false })
    )
    
    (map-set farms
      { farm-id: (get farm-id sensor) }
      (merge farm { active-sensors: (- (get active-sensors farm) u1) })
    )
    
    (ok true)
  )
)

(define-public (reactivate-sensor (sensor-id uint))
  (let (
    (sensor (unwrap! (map-get? sensors { sensor-id: sensor-id }) err-not-found))
    (farm (unwrap! (map-get? farms { farm-id: (get farm-id sensor) }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get owner sensor)) err-unauthorized)
    (asserts! (not (get is-active sensor)) err-invalid-sensor)
    
    (map-set sensors
      { sensor-id: sensor-id }
      (merge sensor { is-active: true })
    )
    
    (map-set farms
      { farm-id: (get farm-id sensor) }
      (merge farm { active-sensors: (+ (get active-sensors farm) u1) })
    )
    
    (ok true)
  )
)

(define-public (update-sensor-maintenance (sensor-id uint))
  (let (
    (sensor (unwrap! (map-get? sensors { sensor-id: sensor-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get owner sensor)) err-unauthorized)
    
    (map-set sensors
      { sensor-id: sensor-id }
      (merge sensor { last-maintenance: stacks-block-height, calibration-date: stacks-block-height })
    )
    
    (ok true)
  )
)

(define-public (transfer-sensor (sensor-id uint) (new-owner principal))
  (let (
    (sensor (unwrap! (map-get? sensors { sensor-id: sensor-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get owner sensor)) err-unauthorized)
    
    (map-set sensors
      { sensor-id: sensor-id }
      (merge sensor { owner: new-owner })
    )
    
    (ok true)
  )
)

;; Data Recording
(define-public (submit-sensor-reading
  (sensor-id uint)
  (temp int)
  (humidity uint)
  (soil-moisture uint)
  (soil-ph uint)
  (nitrogen uint)
  (phosphorus uint)
  (potassium uint)
  (light uint)
  (battery uint)
  (sequence uint)
)
  (let (
    (sensor (unwrap! (map-get? sensors { sensor-id: sensor-id }) err-not-found))
    (farm (unwrap! (map-get? farms { farm-id: (get farm-id sensor) }) err-not-found))
    (new-reading-id (+ (var-get reading-counter) u1))
    (is-owner (is-eq tx-sender (get owner sensor)))
    (operator-record (map-get? farm-operators { farm-id: (get farm-id sensor), operator: tx-sender }))
    (is-operator (match operator-record
      op-data (get authorized op-data)
      false
    ))
  )
    (asserts! (get is-active sensor) err-sensor-inactive)
    (asserts! (or is-owner is-operator) err-unauthorized)
    (asserts! (is-valid-percentage humidity) err-invalid-data)
    (asserts! (is-valid-percentage soil-moisture) err-invalid-data)
    (asserts! (is-valid-ph soil-ph) err-invalid-data)
    (asserts! (is-valid-percentage battery) err-invalid-data)
    
    (map-set sensor-readings
      { reading-id: new-reading-id }
      {
        sensor-id: sensor-id,
        timestamp: stacks-block-height,
        temperature: temp,
        humidity: humidity,
        soil-moisture: soil-moisture,
        soil-ph: soil-ph,
        nitrogen-level: nitrogen,
        phosphorus-level: phosphorus,
        potassium-level: potassium,
        light-intensity: light,
        battery-level: battery,
        sequence-number: sequence
      }
    )
    
    (map-set sensor-latest-reading
      { sensor-id: sensor-id }
      { reading-id: new-reading-id, timestamp: stacks-block-height }
    )
    
    (update-sensor-statistics sensor-id temp humidity stacks-block-height)
    
    (let (
      (current-farm-stats (default-to { total-readings: u0, last-reading-timestamp: u0 } (map-get? farm-stats { farm-id: (get farm-id sensor) })))
    )
      (map-set farm-stats
        { farm-id: (get farm-id sensor) }
        {
          total-readings: (+ (get total-readings current-farm-stats) u1),
          last-reading-timestamp: stacks-block-height
        }
      )
    )
    
    (var-set reading-counter new-reading-id)
    (ok new-reading-id)
  )
)

;; Read-only Functions

(define-read-only (get-sensor-info (sensor-id uint))
  (map-get? sensors { sensor-id: sensor-id })
)

(define-read-only (get-reading-info (reading-id uint))
  (map-get? sensor-readings { reading-id: reading-id })
)

(define-read-only (get-farm-info (farm-id uint))
  (map-get? farms { farm-id: farm-id })
)

(define-read-only (get-sensor-latest-reading (sensor-id uint))
  (map-get? sensor-latest-reading { sensor-id: sensor-id })
)

(define-read-only (get-sensor-statistics (sensor-id uint))
  (map-get? sensor-stats { sensor-id: sensor-id })
)

(define-read-only (get-farm-statistics (farm-id uint))
  (map-get? farm-stats { farm-id: farm-id })
)

(define-read-only (is-sensor-active (sensor-id uint))
  (match (map-get? sensors { sensor-id: sensor-id })
    sensor (ok (get is-active sensor))
    err-not-found
  )
)

(define-read-only (is-farm-operator (farm-id uint) (operator principal))
  (match (map-get? farm-operators { farm-id: farm-id, operator: operator })
    op-data (get authorized op-data)
    false
  )
)

(define-read-only (get-total-sensors)
  (ok (var-get sensor-counter))
)

(define-read-only (get-total-readings)
  (ok (var-get reading-counter))
)

(define-read-only (get-total-farms)
  (ok (var-get total-farms))
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)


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

