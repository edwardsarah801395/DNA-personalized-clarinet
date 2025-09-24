;; Precision Manufacturing Controller Contract
;; Controls 3D printing and CNC machining equipment to create custom clarinet components
;; with tolerances measured in micrometers, tailored to individual genetic profiles

;; Constants for manufacturing control
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_INVALID_SPECIFICATIONS (err u201))
(define-constant ERR_EQUIPMENT_UNAVAILABLE (err u202))
(define-constant ERR_MANUFACTURING_FAILED (err u203))
(define-constant ERR_QUALITY_CHECK_FAILED (err u204))
(define-constant ERR_ORDER_NOT_FOUND (err u205))
(define-constant ERR_INSUFFICIENT_MATERIALS (err u206))

;; Manufacturing precision constants
(define-constant ULTRA_PRECISION_TOLERANCE u1)
(define-constant HIGH_PRECISION_TOLERANCE u5)
(define-constant STANDARD_PRECISION_TOLERANCE u10)
(define-constant MAX_PRODUCTION_QUEUE u20)
(define-constant MIN_QUALITY_SCORE u85)

;; Equipment status constants
(define-constant EQUIPMENT_IDLE "idle")
(define-constant EQUIPMENT_BUSY "busy")
(define-constant EQUIPMENT_MAINTENANCE "maintenance")
(define-constant ORDER_PENDING "pending")
(define-constant ORDER_IN_PROGRESS "in-progress")
(define-constant ORDER_COMPLETED "completed")
(define-constant ORDER_FAILED "failed")

;; Manufacturing equipment tracking
(define-map equipment-status
  { equipment-id: (string-ascii 50) }
  {
    status: (string-ascii 20),
    current-order: (optional uint),
    precision-level: uint,
    last-maintenance: uint,
    total-runtime: uint,
    success-rate: uint,
    material-loaded: (string-ascii 30)
  }
)

;; Production orders management
(define-map production-orders
  { order-id: uint }
  {
    user-id: principal,
    component-type: (string-ascii 50),
    specifications: (string-ascii 200),
    material-type: (string-ascii 30),
    precision-tolerance: uint,
    estimated-completion: uint,
    actual-completion: (optional uint),
    status: (string-ascii 20),
    quality-score: (optional uint),
    assigned-equipment: (optional (string-ascii 50))
  }
)

;; Quality control measurements
(define-map quality-measurements
  { order-id: uint }
  {
    dimensional-accuracy: uint,
    surface-finish: uint,
    material-integrity: uint,
    acoustic-resonance: uint,
    overall-rating: uint,
    inspector-notes: (string-ascii 100),
    certification-level: (string-ascii 30),
    measurement-timestamp: uint
  }
)

;; Manufacturing workflow stages
(define-map workflow-stages
  { order-id: uint, stage-id: uint }
  {
    stage-name: (string-ascii 50),
    start-time: uint,
    completion-time: (optional uint),
    stage-status: (string-ascii 20),
    quality-checkpoint: bool,
    equipment-used: (string-ascii 50),
    operator-notes: (string-ascii 100)
  }
)

;; Material inventory tracking
(define-map material-inventory
  { material-type: (string-ascii 30) }
  {
    available-quantity: uint,
    reserved-quantity: uint,
    unit-cost: uint,
    quality-grade: (string-ascii 20),
    supplier-info: (string-ascii 50),
    last-restocked: uint,
    expiration-date: (optional uint)
  }
)

;; Production metrics and counters
(define-data-var next-order-id uint u1)
(define-data-var total-orders uint u0)
(define-data-var successful-completions uint u0)
(define-data-var average-quality-score uint u0)

;; Public function to initialize manufacturing equipment
(define-public (register-equipment
  (equipment-id (string-ascii 50))
  (precision-level uint)
  (material-type (string-ascii 30))
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (and (> precision-level u0) (<= precision-level u10)) ERR_INVALID_SPECIFICATIONS)
    
    (map-set equipment-status
      { equipment-id: equipment-id }
      {
        status: EQUIPMENT_IDLE,
        current-order: none,
        precision-level: precision-level,
        last-maintenance: stacks-block-height,
        total-runtime: u0,
        success-rate: u100,
        material-loaded: material-type
      }
    )
    
    (ok "Equipment registered successfully")
  )
)

;; Public function to create a new production order
(define-public (create-production-order
  (component-type (string-ascii 50))
  (specifications (string-ascii 200))
  (material-type (string-ascii 30))
  (precision-tolerance uint)
)
  (let
    (
      (order-id (var-get next-order-id))
      (user tx-sender)
      (current-time stacks-block-height)
      (estimated-completion (+ current-time (calculate-production-time precision-tolerance)))
    )
    ;; Validate precision tolerance
    (asserts! (and (>= precision-tolerance u1) (<= precision-tolerance u10)) ERR_INVALID_SPECIFICATIONS)
    
    ;; Check material availability
    (asserts! (is-material-available material-type u1) ERR_INSUFFICIENT_MATERIALS)
    
    ;; Create production order
    (map-set production-orders
      { order-id: order-id }
      {
        user-id: user,
        component-type: component-type,
        specifications: specifications,
        material-type: material-type,
        precision-tolerance: precision-tolerance,
        estimated-completion: estimated-completion,
        actual-completion: none,
        status: ORDER_PENDING,
        quality-score: none,
        assigned-equipment: none
      }
    )
    
    ;; Update counters
    (var-set next-order-id (+ order-id u1))
    (var-set total-orders (+ (var-get total-orders) u1))
    
    ;; Reserve materials
    (reserve-materials material-type u1)
    
    (ok order-id)
  )
)

;; Public function to assign order to equipment and start production
(define-public (start-production (order-id uint) (equipment-id (string-ascii 50)))
  (let
    (
      (order (unwrap! (map-get? production-orders { order-id: order-id }) ERR_ORDER_NOT_FOUND))
      (equipment (unwrap! (map-get? equipment-status { equipment-id: equipment-id }) ERR_EQUIPMENT_UNAVAILABLE))
      (current-time stacks-block-height)
    )
    ;; Verify equipment is available and compatible
    (asserts! (is-eq (get status equipment) EQUIPMENT_IDLE) ERR_EQUIPMENT_UNAVAILABLE)
    (asserts! (>= (get precision-level equipment) (get precision-tolerance order)) ERR_INVALID_SPECIFICATIONS)
    (asserts! (is-eq (get material-loaded equipment) (get material-type order)) ERR_INVALID_SPECIFICATIONS)
    
    ;; Update order status
    (map-set production-orders
      { order-id: order-id }
      (merge order {
        status: ORDER_IN_PROGRESS,
        assigned-equipment: (some equipment-id)
      })
    )
    
    ;; Update equipment status
    (map-set equipment-status
      { equipment-id: equipment-id }
      (merge equipment {
        status: EQUIPMENT_BUSY,
        current-order: (some order-id)
      })
    )
    
    ;; Initialize workflow stages
    (initialize-production-workflow order-id equipment-id)
    
    (ok "Production started successfully")
  )
)

;; Public function to complete production and perform quality control
(define-public (complete-production
  (order-id uint)
  (dimensional-accuracy uint)
  (surface-finish uint)
  (material-integrity uint)
  (acoustic-resonance uint)
)
  (let
    (
      (order (unwrap! (map-get? production-orders { order-id: order-id }) ERR_ORDER_NOT_FOUND))
      (equipment-id (unwrap! (get assigned-equipment order) ERR_INVALID_SPECIFICATIONS))
      (equipment (unwrap! (map-get? equipment-status { equipment-id: equipment-id }) ERR_EQUIPMENT_UNAVAILABLE))
      (current-time stacks-block-height)
      (overall-rating (calculate-overall-quality dimensional-accuracy surface-finish material-integrity acoustic-resonance))
    )
    ;; Validate quality measurements
    (asserts! (and
      (and (>= dimensional-accuracy u0) (<= dimensional-accuracy u100))
      (and (>= surface-finish u0) (<= surface-finish u100))
      (and (>= material-integrity u0) (<= material-integrity u100))
      (and (>= acoustic-resonance u0) (<= acoustic-resonance u100))
    ) ERR_INVALID_SPECIFICATIONS)
    
    ;; Check if quality meets minimum standards
    (asserts! (>= overall-rating MIN_QUALITY_SCORE) ERR_QUALITY_CHECK_FAILED)
    
    ;; Record quality measurements
    (map-set quality-measurements
      { order-id: order-id }
      {
        dimensional-accuracy: dimensional-accuracy,
        surface-finish: surface-finish,
        material-integrity: material-integrity,
        acoustic-resonance: acoustic-resonance,
        overall-rating: overall-rating,
        inspector-notes: (generate-quality-notes overall-rating),
        certification-level: (determine-certification-level overall-rating),
        measurement-timestamp: current-time
      }
    )
    
    ;; Update order completion
    (map-set production-orders
      { order-id: order-id }
      (merge order {
        status: ORDER_COMPLETED,
        quality-score: (some overall-rating),
        actual-completion: (some current-time)
      })
    )
    
    ;; Release equipment
    (map-set equipment-status
      { equipment-id: equipment-id }
      (merge equipment {
        status: EQUIPMENT_IDLE,
        current-order: none,
        total-runtime: (+ (get total-runtime equipment) u10),
        success-rate: (update-success-rate equipment-id overall-rating)
      })
    )
    
    ;; Update global metrics
    (var-set successful-completions (+ (var-get successful-completions) u1))
    (var-set average-quality-score (calculate-average-quality overall-rating))
    
    (ok "Production completed successfully")
  )
)

;; Public function to perform equipment maintenance
(define-public (perform-maintenance (equipment-id (string-ascii 50)))
  (let
    (
      (equipment (unwrap! (map-get? equipment-status { equipment-id: equipment-id }) ERR_EQUIPMENT_UNAVAILABLE))
      (current-time stacks-block-height)
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status equipment) EQUIPMENT_IDLE) ERR_EQUIPMENT_UNAVAILABLE)
    
    (map-set equipment-status
      { equipment-id: equipment-id }
      (merge equipment {
        status: EQUIPMENT_MAINTENANCE,
        last-maintenance: current-time
      })
    )
    
    (ok "Maintenance started")
  )
)

;; Helper function to calculate production time based on precision
(define-private (calculate-production-time (precision-tolerance uint))
  (let
    (
      (base-time u480) ;; 8 hours base
      (precision-multiplier 
        (if (<= precision-tolerance ULTRA_PRECISION_TOLERANCE)
          u3
          (if (<= precision-tolerance HIGH_PRECISION_TOLERANCE)
            u2
            u1
          )
        )
      )
    )
    (* base-time precision-multiplier)
  )
)

;; Helper function to check material availability
(define-private (is-material-available (material-type (string-ascii 30)) (required-quantity uint))
  (match (map-get? material-inventory { material-type: material-type })
    material-info (>= (get available-quantity material-info) required-quantity)
    false
  )
)

;; Helper function to reserve materials
(define-private (reserve-materials (material-type (string-ascii 30)) (quantity uint))
  (match (map-get? material-inventory { material-type: material-type })
    material-info 
      (map-set material-inventory
        { material-type: material-type }
        (merge material-info {
          available-quantity: (- (get available-quantity material-info) quantity),
          reserved-quantity: (+ (get reserved-quantity material-info) quantity)
        })
      )
    false
  )
)

;; Helper function to initialize production workflow
(define-private (initialize-production-workflow (order-id uint) (equipment-id (string-ascii 50)))
  (let
    (
      (current-time stacks-block-height)
    )
    (map-set workflow-stages
      { order-id: order-id, stage-id: u1 }
      {
        stage-name: "material-preparation",
        start-time: current-time,
        completion-time: none,
        stage-status: ORDER_IN_PROGRESS,
        quality-checkpoint: true,
        equipment-used: equipment-id,
        operator-notes: "Initial production stage started"
      }
    )
  )
)

;; Helper function to calculate overall quality score
(define-private (calculate-overall-quality (dimensional uint) (surface uint) (material uint) (acoustic uint))
  (/ (+ dimensional surface material acoustic) u4)
)

;; Helper function to update equipment success rate
(define-private (update-success-rate (equipment-id (string-ascii 50)) (quality-score uint))
  u95 ;; Simplified calculation - would be more complex in real implementation
)

;; Helper function to calculate average quality score
(define-private (calculate-average-quality (new-score uint))
  (let
    (
      (current-avg (var-get average-quality-score))
      (total-completed (var-get successful-completions))
    )
    (if (is-eq total-completed u0)
      new-score
      (/ (+ (* current-avg total-completed) new-score) (+ total-completed u1))
    )
  )
)

;; Helper function to generate quality notes
(define-private (generate-quality-notes (quality-score uint))
  (if (>= quality-score u95)
    "exceptional-quality-product"
    (if (>= quality-score u90)
      "high-quality-specifications-met"
      "standard-quality-acceptable"
    )
  )
)

;; Helper function to determine certification level
(define-private (determine-certification-level (quality-score uint))
  (if (>= quality-score u95)
    "concert-grade-certified"
    (if (>= quality-score u90)
      "professional-grade-certified"
      "performance-grade-certified"
    )
  )
)

;; Read-only functions for data retrieval
(define-read-only (get-production-order (order-id uint))
  (map-get? production-orders { order-id: order-id })
)

(define-read-only (get-equipment-status (equipment-id (string-ascii 50)))
  (map-get? equipment-status { equipment-id: equipment-id })
)

(define-read-only (get-quality-measurements (order-id uint))
  (map-get? quality-measurements { order-id: order-id })
)

(define-read-only (get-production-metrics)
  {
    total-orders: (var-get total-orders),
    successful-completions: (var-get successful-completions),
    average-quality-score: (var-get average-quality-score),
    next-order-id: (var-get next-order-id)
  }
)

(define-read-only (get-material-inventory (material-type (string-ascii 30)))
  (map-get? material-inventory { material-type: material-type })
)

;; Administrative function to update material inventory
(define-public (update-inventory
  (material-type (string-ascii 30))
  (quantity uint)
  (unit-cost uint)
  (quality-grade (string-ascii 20))
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    
    (map-set material-inventory
      { material-type: material-type }
      {
        available-quantity: quantity,
        reserved-quantity: u0,
        unit-cost: unit-cost,
        quality-grade: quality-grade,
        supplier-info: "certified-premium-supplier",
        last-restocked: stacks-block-height,
        expiration-date: none
      }
    )
    
    (ok "Inventory updated successfully")
  )
)


;; title: precision-manufacturing-controller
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

