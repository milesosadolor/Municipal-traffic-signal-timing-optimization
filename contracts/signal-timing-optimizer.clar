;; Signal Timing Optimizer Smart Contract
;; Analyzes traffic patterns, optimizes signal timing, and coordinates corridor signals

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-data (err u103))
(define-constant err-unauthorized (err u104))

;; Data Variables
(define-data-var intersection-counter uint u0)
(define-data-var corridor-counter uint u0)
(define-data-var timing-plan-counter uint u0)

;; Data Maps

;; Intersection profiles storing signal location and configuration
(define-map intersections
    { intersection-id: uint }
    {
        name: (string-ascii 100),
        location: (string-ascii 100),
        approaches: uint,
        lanes: uint,
        engineer: principal,
        active: bool,
        registered-at: uint
    }
)

;; Traffic data records storing volume counts and patterns
(define-map traffic-data
    { intersection-id: uint, timestamp: uint }
    {
        northbound-volume: uint,
        southbound-volume: uint,
        eastbound-volume: uint,
        westbound-volume: uint,
        pedestrian-count: uint,
        peak-hour-factor: uint,
        recorded-by: principal,
        analysis-complete: bool
    }
)

;; Signal timing plans with phase durations and cycle lengths
(define-map timing-plans
    { plan-id: uint }
    {
        intersection-id: uint,
        cycle-length: uint,
        phase-1-duration: uint,
        phase-2-duration: uint,
        phase-3-duration: uint,
        phase-4-duration: uint,
        yellow-interval: uint,
        all-red-interval: uint,
        created-by: principal,
        implemented: bool,
        created-at: uint
    }
)

;; Corridor configurations for signal coordination
(define-map corridors
    { corridor-id: uint }
    {
        name: (string-ascii 100),
        length-miles: uint,
        target-speed: uint,
        direction: (string-ascii 20),
        coordinator: principal,
        active: bool,
        created-at: uint
    }
)

;; Corridor intersections mapping
(define-map corridor-intersections
    { corridor-id: uint, intersection-id: uint }
    {
        sequence-order: uint,
        offset-seconds: uint,
        distance-from-start: uint
    }
)

;; Performance metrics tracking improvements
(define-map performance-metrics
    { intersection-id: uint, period: uint }
    {
        average-delay: uint,
        level-of-service: (string-ascii 10),
        queue-length: uint,
        stops-per-vehicle: uint,
        throughput: uint,
        measured-at: uint,
        measured-by: principal
    }
)

;; Traffic engineer authorization
(define-map authorized-engineers
    { engineer: principal }
    { authorized: bool, authorized-at: uint }
)

;; Read-only functions

(define-read-only (get-intersection (intersection-id uint))
    (map-get? intersections { intersection-id: intersection-id })
)

(define-read-only (get-traffic-data (intersection-id uint) (timestamp uint))
    (map-get? traffic-data { intersection-id: intersection-id, timestamp: timestamp })
)

(define-read-only (get-timing-plan (plan-id uint))
    (map-get? timing-plans { plan-id: plan-id })
)

(define-read-only (get-corridor (corridor-id uint))
    (map-get? corridors { corridor-id: corridor-id })
)

(define-read-only (get-corridor-intersection (corridor-id uint) (intersection-id uint))
    (map-get? corridor-intersections { corridor-id: corridor-id, intersection-id: intersection-id })
)

(define-read-only (get-performance-metrics (intersection-id uint) (period uint))
    (map-get? performance-metrics { intersection-id: intersection-id, period: period })
)

(define-read-only (is-authorized-engineer (engineer principal))
    (default-to false (get authorized (map-get? authorized-engineers { engineer: engineer })))
)

(define-read-only (get-intersection-count)
    (ok (var-get intersection-counter))
)

(define-read-only (get-corridor-count)
    (ok (var-get corridor-counter))
)

(define-read-only (get-timing-plan-count)
    (ok (var-get timing-plan-counter))
)

;; Private functions

(define-private (is-owner)
    (is-eq tx-sender contract-owner)
)

(define-private (is-authorized)
    (or (is-owner) (is-authorized-engineer tx-sender))
)

;; Public functions

;; Authorize traffic engineer
(define-public (authorize-engineer (engineer principal))
    (begin
        (asserts! (is-owner) err-owner-only)
        (ok (map-set authorized-engineers
            { engineer: engineer }
            { authorized: true, authorized-at: stacks-block-height }
        ))
    )
)

;; Revoke engineer authorization
(define-public (revoke-engineer (engineer principal))
    (begin
        (asserts! (is-owner) err-owner-only)
        (ok (map-set authorized-engineers
            { engineer: engineer }
            { authorized: false, authorized-at: stacks-block-height }
        ))
    )
)

;; Register new intersection
(define-public (register-intersection (name (string-ascii 100)) (location (string-ascii 100)) (approaches uint) (lanes uint))
    (let
        (
            (intersection-id (+ (var-get intersection-counter) u1))
        )
        (asserts! (is-authorized) err-unauthorized)
        (asserts! (> approaches u0) err-invalid-data)
        (asserts! (> lanes u0) err-invalid-data)
        (map-set intersections
            { intersection-id: intersection-id }
            {
                name: name,
                location: location,
                approaches: approaches,
                lanes: lanes,
                engineer: tx-sender,
                active: true,
                registered-at: stacks-block-height
            }
        )
        (var-set intersection-counter intersection-id)
        (ok intersection-id)
    )
)

;; Record traffic data
(define-public (record-traffic-data 
    (intersection-id uint)
    (timestamp uint)
    (nb-volume uint)
    (sb-volume uint)
    (eb-volume uint)
    (wb-volume uint)
    (ped-count uint)
    (peak-factor uint))
    (begin
        (asserts! (is-authorized) err-unauthorized)
        (asserts! (is-some (get-intersection intersection-id)) err-not-found)
        (ok (map-set traffic-data
            { intersection-id: intersection-id, timestamp: timestamp }
            {
                northbound-volume: nb-volume,
                southbound-volume: sb-volume,
                eastbound-volume: eb-volume,
                westbound-volume: wb-volume,
                pedestrian-count: ped-count,
                peak-hour-factor: peak-factor,
                recorded-by: tx-sender,
                analysis-complete: false
            }
        ))
    )
)

;; Mark traffic analysis as complete
(define-public (complete-traffic-analysis (intersection-id uint) (timestamp uint))
    (let
        (
            (traffic (unwrap! (get-traffic-data intersection-id timestamp) err-not-found))
        )
        (asserts! (is-authorized) err-unauthorized)
        (ok (map-set traffic-data
            { intersection-id: intersection-id, timestamp: timestamp }
            (merge traffic { analysis-complete: true })
        ))
    )
)

;; Create optimized timing plan
(define-public (create-timing-plan
    (intersection-id uint)
    (cycle-length uint)
    (phase1 uint)
    (phase2 uint)
    (phase3 uint)
    (phase4 uint)
    (yellow uint)
    (all-red uint))
    (let
        (
            (plan-id (+ (var-get timing-plan-counter) u1))
        )
        (asserts! (is-authorized) err-unauthorized)
        (asserts! (is-some (get-intersection intersection-id)) err-not-found)
        (asserts! (> cycle-length u0) err-invalid-data)
        (asserts! (<= (+ (+ (+ phase1 phase2) (+ phase3 phase4)) (+ yellow all-red)) cycle-length) err-invalid-data)
        (map-set timing-plans
            { plan-id: plan-id }
            {
                intersection-id: intersection-id,
                cycle-length: cycle-length,
                phase-1-duration: phase1,
                phase-2-duration: phase2,
                phase-3-duration: phase3,
                phase-4-duration: phase4,
                yellow-interval: yellow,
                all-red-interval: all-red,
                created-by: tx-sender,
                implemented: false,
                created-at: stacks-block-height
            }
        )
        (var-set timing-plan-counter plan-id)
        (ok plan-id)
    )
)

;; Implement timing plan
(define-public (implement-timing-plan (plan-id uint))
    (let
        (
            (plan (unwrap! (get-timing-plan plan-id) err-not-found))
        )
        (asserts! (is-authorized) err-unauthorized)
        (ok (map-set timing-plans
            { plan-id: plan-id }
            (merge plan { implemented: true })
        ))
    )
)

;; Create corridor for signal coordination
(define-public (create-corridor (name (string-ascii 100)) (length uint) (speed uint) (direction (string-ascii 20)))
    (let
        (
            (corridor-id (+ (var-get corridor-counter) u1))
        )
        (asserts! (is-authorized) err-unauthorized)
        (asserts! (> length u0) err-invalid-data)
        (asserts! (> speed u0) err-invalid-data)
        (map-set corridors
            { corridor-id: corridor-id }
            {
                name: name,
                length-miles: length,
                target-speed: speed,
                direction: direction,
                coordinator: tx-sender,
                active: true,
                created-at: stacks-block-height
            }
        )
        (var-set corridor-counter corridor-id)
        (ok corridor-id)
    )
)

;; Add intersection to corridor with coordination offset
(define-public (add-intersection-to-corridor (corridor-id uint) (intersection-id uint) (sequence uint) (offset uint) (distance uint))
    (begin
        (asserts! (is-authorized) err-unauthorized)
        (asserts! (is-some (get-corridor corridor-id)) err-not-found)
        (asserts! (is-some (get-intersection intersection-id)) err-not-found)
        (ok (map-set corridor-intersections
            { corridor-id: corridor-id, intersection-id: intersection-id }
            {
                sequence-order: sequence,
                offset-seconds: offset,
                distance-from-start: distance
            }
        ))
    )
)

;; Update corridor intersection offset for coordination
(define-public (update-corridor-offset (corridor-id uint) (intersection-id uint) (new-offset uint))
    (let
        (
            (existing (unwrap! (get-corridor-intersection corridor-id intersection-id) err-not-found))
        )
        (asserts! (is-authorized) err-unauthorized)
        (ok (map-set corridor-intersections
            { corridor-id: corridor-id, intersection-id: intersection-id }
            (merge existing { offset-seconds: new-offset })
        ))
    )
)

;; Record performance metrics
(define-public (record-performance
    (intersection-id uint)
    (period uint)
    (delay uint)
    (los (string-ascii 10))
    (queue uint)
    (stops uint)
    (throughput uint))
    (begin
        (asserts! (is-authorized) err-unauthorized)
        (asserts! (is-some (get-intersection intersection-id)) err-not-found)
        (ok (map-set performance-metrics
            { intersection-id: intersection-id, period: period }
            {
                average-delay: delay,
                level-of-service: los,
                queue-length: queue,
                stops-per-vehicle: stops,
                throughput: throughput,
                measured-at: stacks-block-height,
                measured-by: tx-sender
            }
        ))
    )
)

;; Deactivate intersection
(define-public (deactivate-intersection (intersection-id uint))
    (let
        (
            (intersection (unwrap! (get-intersection intersection-id) err-not-found))
        )
        (asserts! (is-authorized) err-unauthorized)
        (ok (map-set intersections
            { intersection-id: intersection-id }
            (merge intersection { active: false })
        ))
    )
)

;; Deactivate corridor
(define-public (deactivate-corridor (corridor-id uint))
    (let
        (
            (corridor (unwrap! (get-corridor corridor-id) err-not-found))
        )
        (asserts! (is-authorized) err-unauthorized)
        (ok (map-set corridors
            { corridor-id: corridor-id }
            (merge corridor { active: false })
        ))
    )
)
