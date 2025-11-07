;; Facility Scheduler Smart Contract
;; Manages facility reservations, league scheduling, maintenance tracking, and fee processing

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized (err u101))
(define-constant err-not-found (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-time-conflict (err u105))
(define-constant err-facility-unavailable (err u106))
(define-constant err-insufficient-payment (err u107))
(define-constant err-reservation-not-active (err u108))

;; Data Variables
(define-data-var facility-manager principal contract-owner)
(define-data-var facility-counter uint u0)
(define-data-var reservation-counter uint u0)
(define-data-var league-counter uint u0)
(define-data-var maintenance-counter uint u0)

;; Data Maps

;; Facility Management
(define-map facilities
    { facility-id: uint }
    {
        name: (string-ascii 100),
        facility-type: (string-ascii 50),
        capacity: uint,
        hourly-rate: uint,
        location: (string-ascii 200),
        is-indoor: bool,
        is-available: bool,
        maintenance-status: (string-ascii 20)
    }
)

;; Reservation System
(define-map reservations
    { reservation-id: uint }
    {
        facility-id: uint,
        reserver: principal,
        start-time: uint,
        end-time: uint,
        purpose: (string-ascii 100),
        fee-paid: uint,
        status: (string-ascii 20),
        created-at: uint,
        is-recurring: bool
    }
)

;; League Management
(define-map leagues
    { league-id: uint }
    {
        name: (string-ascii 100),
        sport-type: (string-ascii 50),
        season-start: uint,
        season-end: uint,
        administrator: principal,
        max-teams: uint,
        current-teams: uint,
        registration-fee: uint,
        is-active: bool
    }
)

;; Game Schedule
(define-map games
    { game-id: uint }
    {
        league-id: uint,
        reservation-id: uint,
        home-team: (string-ascii 50),
        away-team: (string-ascii 50),
        game-date: uint,
        status: (string-ascii 20),
        score-home: (optional uint),
        score-away: (optional uint)
    }
)

;; Maintenance Tracking
(define-map maintenance-records
    { maintenance-id: uint }
    {
        facility-id: uint,
        maintenance-type: (string-ascii 50),
        scheduled-date: uint,
        completion-date: (optional uint),
        priority: (string-ascii 20),
        description: (string-utf8 256),
        assigned-to: (optional principal),
        status: (string-ascii 20),
        cost: uint
    }
)

;; Fee Structure
(define-map fee-structures
    { facility-id: uint }
    {
        base-hourly-rate: uint,
        peak-hourly-rate: uint,
        resident-discount: uint,
        league-discount: uint,
        multi-hour-discount: uint
    }
)

;; Usage Statistics
(define-map facility-statistics
    { facility-id: uint }
    {
        total-reservations: uint,
        total-hours-booked: uint,
        total-revenue: uint,
        maintenance-hours: uint,
        average-rating: uint
    }
)

;; User Reservation History
(define-map user-reservations
    { user: principal }
    { reservation-ids: (list 50 uint) }
)

;; Facility Reservations
(define-map facility-bookings
    { facility-id: uint }
    { reservation-ids: (list 100 uint) }
)

;; League Teams
(define-map league-teams
    { league-id: uint }
    { team-names: (list 20 (string-ascii 50)) }
)

;; Authorization Maps
(define-map facility-managers
    { manager: principal }
    { authorized: bool, facilities: (list 10 uint) }
)

(define-map league-administrators
    { admin: principal }
    { authorized: bool, leagues: (list 5 uint) }
)

(define-map maintenance-staff
    { staff: principal }
    { authorized: bool, specialization: (string-ascii 50) }
)

;; Helper Functions

;; Check if caller is contract owner
(define-private (is-contract-owner)
    (is-eq tx-sender (var-get facility-manager))
)

;; Check if user is facility manager
(define-private (is-facility-manager (manager principal))
    (default-to false (get authorized (map-get? facility-managers { manager: manager })))
)

;; Check if user is league admin
(define-private (is-league-admin (admin principal))
    (default-to false (get authorized (map-get? league-administrators { admin: admin })))
)

;; Check if user is maintenance staff
(define-private (is-maintenance-staff (staff principal))
    (default-to false (get authorized (map-get? maintenance-staff { staff: staff })))
)

;; Public Functions - Administrative

;; Authorize facility manager
(define-public (authorize-facility-manager (manager principal))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (ok (map-set facility-managers
            { manager: manager }
            { authorized: true, facilities: (list) }
        ))
    )
)

;; Authorize league administrator
(define-public (authorize-league-admin (admin principal))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (ok (map-set league-administrators
            { admin: admin }
            { authorized: true, leagues: (list) }
        ))
    )
)

;; Authorize maintenance staff
(define-public (authorize-maintenance-staff (staff principal) (specialization (string-ascii 50)))
    (begin
        (asserts! (is-contract-owner) err-owner-only)
        (ok (map-set maintenance-staff
            { staff: staff }
            { authorized: true, specialization: specialization }
        ))
    )
)

;; Public Functions - Facility Management

;; Register new facility
(define-public (register-facility
    (name (string-ascii 100))
    (facility-type (string-ascii 50))
    (capacity uint)
    (hourly-rate uint)
    (location (string-ascii 200))
    (is-indoor bool))
    (let
        (
            (facility-id (+ (var-get facility-counter) u1))
        )
        (asserts! (or (is-contract-owner) (is-facility-manager tx-sender)) err-unauthorized)
        
        (map-set facilities
            { facility-id: facility-id }
            {
                name: name,
                facility-type: facility-type,
                capacity: capacity,
                hourly-rate: hourly-rate,
                location: location,
                is-indoor: is-indoor,
                is-available: true,
                maintenance-status: "operational"
            }
        )
        
        ;; Initialize fee structure
        (map-set fee-structures
            { facility-id: facility-id }
            {
                base-hourly-rate: hourly-rate,
                peak-hourly-rate: (+ hourly-rate (/ hourly-rate u2)),
                resident-discount: u10,
                league-discount: u15,
                multi-hour-discount: u5
            }
        )
        
        ;; Initialize statistics
        (map-set facility-statistics
            { facility-id: facility-id }
            {
                total-reservations: u0,
                total-hours-booked: u0,
                total-revenue: u0,
                maintenance-hours: u0,
                average-rating: u0
            }
        )
        
        (var-set facility-counter facility-id)
        (ok facility-id)
    )
)

;; Update facility availability
(define-public (update-facility-availability (facility-id uint) (is-available bool))
    (let
        (
            (facility (unwrap! (map-get? facilities { facility-id: facility-id }) err-not-found))
        )
        (asserts! (or (is-contract-owner) (is-facility-manager tx-sender)) err-unauthorized)
        (ok (map-set facilities
            { facility-id: facility-id }
            (merge facility { is-available: is-available })
        ))
    )
)

;; Public Functions - Reservation System

;; Create reservation
(define-public (create-reservation
    (facility-id uint)
    (start-time uint)
    (end-time uint)
    (purpose (string-ascii 100))
    (fee-paid uint)
    (is-recurring bool))
    (let
        (
            (reservation-id (+ (var-get reservation-counter) u1))
            (facility (unwrap! (map-get? facilities { facility-id: facility-id }) err-not-found))
            (duration (- end-time start-time))
        )
        (asserts! (get is-available facility) err-facility-unavailable)
        (asserts! (> end-time start-time) err-invalid-input)
        (asserts! (>= fee-paid (get hourly-rate facility)) err-insufficient-payment)
        
        (map-set reservations
            { reservation-id: reservation-id }
            {
                facility-id: facility-id,
                reserver: tx-sender,
                start-time: start-time,
                end-time: end-time,
                purpose: purpose,
                fee-paid: fee-paid,
                status: "confirmed",
                created-at: block-height,
                is-recurring: is-recurring
            }
        )
        
        ;; Update user reservation history
        (let
            (
                (user-history (default-to { reservation-ids: (list) }
                    (map-get? user-reservations { user: tx-sender })))
            )
            (map-set user-reservations
                { user: tx-sender }
                { reservation-ids: (unwrap! (as-max-len?
                    (append (get reservation-ids user-history) reservation-id) u50) err-invalid-input) }
            )
        )
        
        ;; Update facility bookings
        (let
            (
                (facility-history (default-to { reservation-ids: (list) }
                    (map-get? facility-bookings { facility-id: facility-id })))
            )
            (map-set facility-bookings
                { facility-id: facility-id }
                { reservation-ids: (unwrap! (as-max-len?
                    (append (get reservation-ids facility-history) reservation-id) u100) err-invalid-input) }
            )
        )
        
        ;; Update statistics
        (let
            (
                (stats (unwrap! (map-get? facility-statistics { facility-id: facility-id }) err-not-found))
            )
            (map-set facility-statistics
                { facility-id: facility-id }
                (merge stats {
                    total-reservations: (+ (get total-reservations stats) u1),
                    total-hours-booked: (+ (get total-hours-booked stats) duration),
                    total-revenue: (+ (get total-revenue stats) fee-paid)
                })
            )
        )
        
        (var-set reservation-counter reservation-id)
        (ok reservation-id)
    )
)

;; Cancel reservation
(define-public (cancel-reservation (reservation-id uint))
    (let
        (
            (reservation (unwrap! (map-get? reservations { reservation-id: reservation-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get reserver reservation)) err-unauthorized)
        (asserts! (is-eq (get status reservation) "confirmed") err-reservation-not-active)
        
        (ok (map-set reservations
            { reservation-id: reservation-id }
            (merge reservation { status: "cancelled" })
        ))
    )
)

;; Public Functions - League Management

;; Create league
(define-public (create-league
    (name (string-ascii 100))
    (sport-type (string-ascii 50))
    (season-start uint)
    (season-end uint)
    (max-teams uint)
    (registration-fee uint))
    (let
        (
            (league-id (+ (var-get league-counter) u1))
        )
        (asserts! (or (is-contract-owner) (is-league-admin tx-sender)) err-unauthorized)
        (asserts! (> season-end season-start) err-invalid-input)
        
        (map-set leagues
            { league-id: league-id }
            {
                name: name,
                sport-type: sport-type,
                season-start: season-start,
                season-end: season-end,
                administrator: tx-sender,
                max-teams: max-teams,
                current-teams: u0,
                registration-fee: registration-fee,
                is-active: true
            }
        )
        
        ;; Initialize team list
        (map-set league-teams
            { league-id: league-id }
            { team-names: (list) }
        )
        
        (var-set league-counter league-id)
        (ok league-id)
    )
)

;; Register team to league
(define-public (register-team-to-league (league-id uint) (team-name (string-ascii 50)))
    (let
        (
            (league (unwrap! (map-get? leagues { league-id: league-id }) err-not-found))
            (teams (unwrap! (map-get? league-teams { league-id: league-id }) err-not-found))
        )
        (asserts! (< (get current-teams league) (get max-teams league)) err-invalid-input)
        (asserts! (get is-active league) err-invalid-input)
        
        (map-set league-teams
            { league-id: league-id }
            { team-names: (unwrap! (as-max-len?
                (append (get team-names teams) team-name) u20) err-invalid-input) }
        )
        
        (ok (map-set leagues
            { league-id: league-id }
            (merge league { current-teams: (+ (get current-teams league) u1) })
        ))
    )
)

;; Schedule game
(define-public (schedule-game
    (game-id uint)
    (league-id uint)
    (reservation-id uint)
    (home-team (string-ascii 50))
    (away-team (string-ascii 50))
    (game-date uint))
    (let
        (
            (league (unwrap! (map-get? leagues { league-id: league-id }) err-not-found))
            (reservation (unwrap! (map-get? reservations { reservation-id: reservation-id }) err-not-found))
        )
        (asserts! (or (is-contract-owner) (is-league-admin tx-sender)) err-unauthorized)
        (asserts! (is-eq (get status reservation) "confirmed") err-reservation-not-active)
        
        (ok (map-set games
            { game-id: game-id }
            {
                league-id: league-id,
                reservation-id: reservation-id,
                home-team: home-team,
                away-team: away-team,
                game-date: game-date,
                status: "scheduled",
                score-home: none,
                score-away: none
            }
        ))
    )
)

;; Update game score
(define-public (update-game-score (game-id uint) (score-home uint) (score-away uint))
    (let
        (
            (game (unwrap! (map-get? games { game-id: game-id }) err-not-found))
        )
        (asserts! (or (is-contract-owner) (is-league-admin tx-sender)) err-unauthorized)
        
        (ok (map-set games
            { game-id: game-id }
            (merge game {
                status: "completed",
                score-home: (some score-home),
                score-away: (some score-away)
            })
        ))
    )
)

;; Public Functions - Maintenance Management

;; Schedule maintenance
(define-public (schedule-maintenance
    (facility-id uint)
    (maintenance-type (string-ascii 50))
    (scheduled-date uint)
    (priority (string-ascii 20))
    (description (string-utf8 256))
    (cost uint))
    (let
        (
            (maintenance-id (+ (var-get maintenance-counter) u1))
            (facility (unwrap! (map-get? facilities { facility-id: facility-id }) err-not-found))
        )
        (asserts! (or (is-contract-owner) (is-facility-manager tx-sender) (is-maintenance-staff tx-sender)) err-unauthorized)
        
        (map-set maintenance-records
            { maintenance-id: maintenance-id }
            {
                facility-id: facility-id,
                maintenance-type: maintenance-type,
                scheduled-date: scheduled-date,
                completion-date: none,
                priority: priority,
                description: description,
                assigned-to: none,
                status: "scheduled",
                cost: cost
            }
        )
        
        ;; Update facility maintenance status
        (map-set facilities
            { facility-id: facility-id }
            (merge facility { maintenance-status: "scheduled" })
        )
        
        (var-set maintenance-counter maintenance-id)
        (ok maintenance-id)
    )
)

;; Complete maintenance
(define-public (complete-maintenance (maintenance-id uint))
    (let
        (
            (maintenance (unwrap! (map-get? maintenance-records { maintenance-id: maintenance-id }) err-not-found))
            (facility (unwrap! (map-get? facilities { facility-id: (get facility-id maintenance) }) err-not-found))
        )
        (asserts! (or (is-contract-owner) (is-maintenance-staff tx-sender)) err-unauthorized)
        
        (map-set maintenance-records
            { maintenance-id: maintenance-id }
            (merge maintenance {
                completion-date: (some block-height),
                status: "completed",
                assigned-to: (some tx-sender)
            })
        )
        
        ;; Update facility status
        (ok (map-set facilities
            { facility-id: (get facility-id maintenance) }
            (merge facility { maintenance-status: "operational" })
        ))
    )
)

;; Read-only Functions

;; Get facility details
(define-read-only (get-facility (facility-id uint))
    (map-get? facilities { facility-id: facility-id })
)

;; Get reservation details
(define-read-only (get-reservation (reservation-id uint))
    (map-get? reservations { reservation-id: reservation-id })
)

;; Get league details
(define-read-only (get-league (league-id uint))
    (map-get? leagues { league-id: league-id })
)

;; Get game details
(define-read-only (get-game (game-id uint))
    (map-get? games { game-id: game-id })
)

;; Get maintenance record
(define-read-only (get-maintenance-record (maintenance-id uint))
    (map-get? maintenance-records { maintenance-id: maintenance-id })
)

;; Get facility statistics
(define-read-only (get-facility-statistics (facility-id uint))
    (map-get? facility-statistics { facility-id: facility-id })
)

;; Get user reservations
(define-read-only (get-user-reservations (user principal))
    (map-get? user-reservations { user: user })
)

;; Get facility bookings
(define-read-only (get-facility-bookings (facility-id uint))
    (map-get? facility-bookings { facility-id: facility-id })
)

;; Get league teams
(define-read-only (get-league-teams (league-id uint))
    (map-get? league-teams { league-id: league-id })
)

;; Get fee structure
(define-read-only (get-fee-structure (facility-id uint))
    (map-get? fee-structures { facility-id: facility-id })
)

;; Get current counters
(define-read-only (get-counters)
    {
        facilities: (var-get facility-counter),
        reservations: (var-get reservation-counter),
        leagues: (var-get league-counter),
        maintenance: (var-get maintenance-counter)
    }
)

;; Check manager authorization
(define-read-only (check-facility-manager-auth (manager principal))
    (is-facility-manager manager)
)

;; Check league admin authorization
(define-read-only (check-league-admin-auth (admin principal))
    (is-league-admin admin)
)

;; Check maintenance staff authorization
(define-read-only (check-maintenance-staff-auth (staff principal))
    (is-maintenance-staff staff)
)
