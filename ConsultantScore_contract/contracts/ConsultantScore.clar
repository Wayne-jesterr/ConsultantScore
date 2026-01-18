;; title: ConsultantScore
;; version: 1.0.0
;; summary: Consultant reputation oracle with portfolio-backed scoring
;; description: Measures project success rates, client satisfaction, and industry expertise
;;              with time-decay updates for accurate reputation tracking

;; ========================================
;; TRAITS
;; ========================================

;; ========================================
;; CONSTANTS
;; ========================================

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-CONSULTANT-NOT-FOUND (err u101))
(define-constant ERR-CONSULTANT-EXISTS (err u102))
(define-constant ERR-PROJECT-NOT-FOUND (err u103))
(define-constant ERR-PROJECT-EXISTS (err u104))
(define-constant ERR-INVALID-RATING (err u105))
(define-constant ERR-INVALID-SCORE (err u106))
(define-constant ERR-NOT-CLIENT (err u107))
(define-constant ERR-PROJECT-ALREADY-RATED (err u108))
(define-constant ERR-PROJECT-NOT-COMPLETED (err u109))
(define-constant ERR-INVALID-INDUSTRY (err u110))
(define-constant ERR-SELF-RATING (err u111))

;; Score constants
(define-constant MAX-SCORE u1000)        ;; Maximum score (100.0 with 1 decimal)
(define-constant MIN-SCORE u0)
(define-constant INITIAL-SCORE u500)     ;; Starting score (50.0)
(define-constant MAX-RATING u5)          ;; 1-5 star rating
(define-constant DECAY-FACTOR u95)       ;; 95% retention per decay period
(define-constant DECAY-BLOCKS u4320)     ;; ~30 days at 10min blocks

;; Weight constants for composite score (must sum to 100)
(define-constant WEIGHT-SUCCESS-RATE u40)
(define-constant WEIGHT-SATISFACTION u35)
(define-constant WEIGHT-EXPERTISE u25)

;; ========================================
;; DATA VARIABLES
;; ========================================

(define-data-var next-project-id uint u1)
(define-data-var total-consultants uint u0)
(define-data-var authorized-oracle principal CONTRACT-OWNER)

;; ========================================
;; DATA MAPS
;; ========================================

;; Main consultant profile
(define-map consultants
    principal
    {
        name: (string-utf8 100),
        registered-at: uint,
        total-projects: uint,
        successful-projects: uint,
        failed-projects: uint,
        total-ratings: uint,
        rating-sum: uint,
        composite-score: uint,
        last-activity-block: uint,
        is-active: bool
    }
)

;; Industry expertise scores (0-1000)
(define-map consultant-expertise
    { consultant: principal, industry: (string-ascii 50) }
    {
        score: uint,
        projects-count: uint,
        last-updated: uint
    }
)

;; Project records
(define-map projects
    uint
    {
        consultant: principal,
        client: principal,
        title: (string-utf8 200),
        industry: (string-ascii 50),
        created-at: uint,
        completed-at: uint,
        status: (string-ascii 20),   ;; "active", "completed", "failed", "cancelled"
        client-rating: uint,
        client-feedback: (string-utf8 500),
        is-rated: bool
    }
)

;; Client-consultant relationship tracking
(define-map client-projects
    { client: principal, consultant: principal }
    { project-count: uint, total-spent: uint }
)

;; Portfolio evidence links
(define-map portfolio-items
    { consultant: principal, project-id: uint }
    {
        evidence-hash: (buff 32),
        description: (string-utf8 300),
        verified: bool
    }
)

;; Authorized raters (can be expanded for DAO governance)
(define-map authorized-raters principal bool)

;; ========================================
;; PRIVATE FUNCTIONS
;; ========================================

;; Check if caller is contract owner
(define-private (is-owner)
    (is-eq tx-sender CONTRACT-OWNER)
)

;; Check if caller is authorized oracle
(define-private (is-oracle)
    (is-eq tx-sender (var-get authorized-oracle))
)

;; Calculate time-decayed score
(define-private (apply-time-decay (score uint) (last-block uint))
    (let (
        (blocks-elapsed (- stacks-block-height last-block))
        (decay-periods (/ blocks-elapsed DECAY-BLOCKS))
    )
        (if (is-eq decay-periods u0)
            score
            (let (
                (decay-multiplier (pow DECAY-FACTOR decay-periods))
                (decayed-score (/ (* score decay-multiplier) (pow u100 decay-periods)))
            )
                (if (< decayed-score MIN-SCORE)
                    MIN-SCORE
                    decayed-score
                )
            )
        )
    )
)

;; Calculate success rate component (0-1000)
(define-private (calculate-success-rate (successful uint) (total uint))
    (if (is-eq total u0)
        INITIAL-SCORE
        (/ (* successful MAX-SCORE) total)
    )
)

;; Calculate satisfaction component from ratings (0-1000)
(define-private (calculate-satisfaction (rating-sum uint) (total-ratings uint))
    (if (is-eq total-ratings u0)
        INITIAL-SCORE
        (/ (* rating-sum u200) total-ratings)  ;; Convert 1-5 to 0-1000
    )
)

;; Calculate weighted composite score
(define-private (calculate-composite-score
    (success-rate uint)
    (satisfaction uint)
    (expertise uint))
    (let (
        (weighted-success (/ (* success-rate WEIGHT-SUCCESS-RATE) u100))
        (weighted-satisfaction (/ (* satisfaction WEIGHT-SATISFACTION) u100))
        (weighted-expertise (/ (* expertise WEIGHT-EXPERTISE) u100))
    )
        (+ (+ weighted-success weighted-satisfaction) weighted-expertise)
    )
)

;; Update consultant composite score
(define-private (update-composite-score (consultant-addr principal))
    (match (map-get? consultants consultant-addr)
        consultant-data
        (let (
            (success-rate (calculate-success-rate
                (get successful-projects consultant-data)
                (get total-projects consultant-data)))
            (satisfaction (calculate-satisfaction
                (get rating-sum consultant-data)
                (get total-ratings consultant-data)))
            (expertise INITIAL-SCORE)  ;; Default expertise, can be enhanced
            (new-composite (calculate-composite-score success-rate satisfaction expertise))
        )
            (map-set consultants consultant-addr
                (merge consultant-data {
                    composite-score: new-composite,
                    last-activity-block: stacks-block-height
                })
            )
            (ok new-composite)
        )
        ERR-CONSULTANT-NOT-FOUND
    )
)

;; ========================================
;; PUBLIC FUNCTIONS
;; ========================================

;; Register a new consultant
(define-public (register-consultant (name (string-utf8 100)))
    (let (
        (consultant-addr tx-sender)
    )
        (asserts! (is-none (map-get? consultants consultant-addr)) ERR-CONSULTANT-EXISTS)
        (map-set consultants consultant-addr {
            name: name,
            registered-at: stacks-block-height,
            total-projects: u0,
            successful-projects: u0,
            failed-projects: u0,
            total-ratings: u0,
            rating-sum: u0,
            composite-score: INITIAL-SCORE,
            last-activity-block: stacks-block-height,
            is-active: true
        })
        (var-set total-consultants (+ (var-get total-consultants) u1))
        (ok true)
    )
)

;; Create a new project
(define-public (create-project
    (consultant-addr principal)
    (title (string-utf8 200))
    (industry (string-ascii 50)))
    (let (
        (project-id (var-get next-project-id))
        (client-addr tx-sender)
    )
        (asserts! (is-some (map-get? consultants consultant-addr)) ERR-CONSULTANT-NOT-FOUND)
        (asserts! (not (is-eq client-addr consultant-addr)) ERR-SELF-RATING)

        (map-set projects project-id {
            consultant: consultant-addr,
            client: client-addr,
            title: title,
            industry: industry,
            created-at: stacks-block-height,
            completed-at: u0,
            status: "active",
            client-rating: u0,
            client-feedback: u"",
            is-rated: false
        })

        ;; Update consultant project count
        (match (map-get? consultants consultant-addr)
            consultant-data
            (map-set consultants consultant-addr
                (merge consultant-data {
                    total-projects: (+ (get total-projects consultant-data) u1),
                    last-activity-block: stacks-block-height
                })
            )
            false
        )

        ;; Update client-consultant relationship
        (match (map-get? client-projects { client: client-addr, consultant: consultant-addr })
            existing
            (map-set client-projects
                { client: client-addr, consultant: consultant-addr }
                {
                    project-count: (+ (get project-count existing) u1),
                    total-spent: (get total-spent existing)
                }
            )
            (map-set client-projects
                { client: client-addr, consultant: consultant-addr }
                { project-count: u1, total-spent: u0 }
            )
        )

        (var-set next-project-id (+ project-id u1))
        (ok project-id)
    )
)

;; Mark project as completed
(define-public (complete-project (project-id uint))
    (match (map-get? projects project-id)
        project-data
        (begin
            (asserts! (or
                (is-eq tx-sender (get consultant project-data))
                (is-eq tx-sender (get client project-data))
                (is-oracle)
            ) ERR-NOT-AUTHORIZED)
            (asserts! (is-eq (get status project-data) "active") ERR-PROJECT-NOT-FOUND)

            (map-set projects project-id
                (merge project-data {
                    status: "completed",
                    completed-at: stacks-block-height
                })
            )

            ;; Update consultant successful projects
            (match (map-get? consultants (get consultant project-data))
                consultant-data
                (begin
                    (map-set consultants (get consultant project-data)
                        (merge consultant-data {
                            successful-projects: (+ (get successful-projects consultant-data) u1),
                            last-activity-block: stacks-block-height
                        })
                    )
                    (unwrap-panic (update-composite-score (get consultant project-data)))
                    true
                )
                true
            )
            (ok true)
        )
        ERR-PROJECT-NOT-FOUND
    )
)

;; Mark project as failed
(define-public (fail-project (project-id uint))
    (match (map-get? projects project-id)
        project-data
        (begin
            (asserts! (or
                (is-eq tx-sender (get client project-data))
                (is-oracle)
            ) ERR-NOT-AUTHORIZED)
            (asserts! (is-eq (get status project-data) "active") ERR-PROJECT-NOT-FOUND)

            (map-set projects project-id
                (merge project-data {
                    status: "failed",
                    completed-at: stacks-block-height
                })
            )

            ;; Update consultant failed projects
            (match (map-get? consultants (get consultant project-data))
                consultant-data
                (begin
                    (map-set consultants (get consultant project-data)
                        (merge consultant-data {
                            failed-projects: (+ (get failed-projects consultant-data) u1),
                            last-activity-block: stacks-block-height
                        })
                    )
                    (unwrap-panic (update-composite-score (get consultant project-data)))
                    true
                )
                true
            )
            (ok true)
        )
        ERR-PROJECT-NOT-FOUND
    )
)

;; Rate a completed project (client only)
(define-public (rate-project
    (project-id uint)
    (rating uint)
    (feedback (string-utf8 500)))
    (match (map-get? projects project-id)
        project-data
        (begin
            (asserts! (is-eq tx-sender (get client project-data)) ERR-NOT-CLIENT)
            (asserts! (is-eq (get status project-data) "completed") ERR-PROJECT-NOT-COMPLETED)
            (asserts! (not (get is-rated project-data)) ERR-PROJECT-ALREADY-RATED)
            (asserts! (and (>= rating u1) (<= rating MAX-RATING)) ERR-INVALID-RATING)

            ;; Update project with rating
            (map-set projects project-id
                (merge project-data {
                    client-rating: rating,
                    client-feedback: feedback,
                    is-rated: true
                })
            )

            ;; Update consultant ratings
            (match (map-get? consultants (get consultant project-data))
                consultant-data
                (begin
                    (map-set consultants (get consultant project-data)
                        (merge consultant-data {
                            total-ratings: (+ (get total-ratings consultant-data) u1),
                            rating-sum: (+ (get rating-sum consultant-data) rating),
                            last-activity-block: stacks-block-height
                        })
                    )
                    (unwrap-panic (update-composite-score (get consultant project-data)))
                    true
                )
                true
            )

            ;; Update industry expertise
            (let (
                (consultant-addr (get consultant project-data))
                (industry (get industry project-data))
            )
                (match (map-get? consultant-expertise { consultant: consultant-addr, industry: industry })
                    existing-expertise
                    (let (
                        (new-count (+ (get projects-count existing-expertise) u1))
                        (rating-contribution (* rating u200))  ;; Convert 1-5 to contribution
                        (new-score (/ (+ (* (get score existing-expertise) (get projects-count existing-expertise)) rating-contribution) new-count))
                    )
                        (map-set consultant-expertise
                            { consultant: consultant-addr, industry: industry }
                            {
                                score: new-score,
                                projects-count: new-count,
                                last-updated: stacks-block-height
                            }
                        )
                    )
                    (map-set consultant-expertise
                        { consultant: consultant-addr, industry: industry }
                        {
                            score: (* rating u200),
                            projects-count: u1,
                            last-updated: stacks-block-height
                        }
                    )
                )
            )
            (ok true)
        )
        ERR-PROJECT-NOT-FOUND
    )
)

;; Add portfolio evidence
(define-public (add-portfolio-item
    (project-id uint)
    (evidence-hash (buff 32))
    (description (string-utf8 300)))
    (match (map-get? projects project-id)
        project-data
        (begin
            (asserts! (is-eq tx-sender (get consultant project-data)) ERR-NOT-AUTHORIZED)
            (map-set portfolio-items
                { consultant: tx-sender, project-id: project-id }
                {
                    evidence-hash: evidence-hash,
                    description: description,
                    verified: false
                }
            )
            (ok true)
        )
        ERR-PROJECT-NOT-FOUND
    )
)

;; Verify portfolio item (oracle only)
(define-public (verify-portfolio-item (consultant-addr principal) (project-id uint))
    (begin
        (asserts! (is-oracle) ERR-NOT-AUTHORIZED)
        (match (map-get? portfolio-items { consultant: consultant-addr, project-id: project-id })
            item
            (begin
                (map-set portfolio-items
                    { consultant: consultant-addr, project-id: project-id }
                    (merge item { verified: true })
                )
                (ok true)
            )
            ERR-PROJECT-NOT-FOUND
        )
    )
)

;; Apply time decay to consultant score (can be called by anyone)
(define-public (apply-decay (consultant-addr principal))
    (match (map-get? consultants consultant-addr)
        consultant-data
        (let (
            (decayed-score (apply-time-decay
                (get composite-score consultant-data)
                (get last-activity-block consultant-data)))
        )
            (map-set consultants consultant-addr
                (merge consultant-data {
                    composite-score: decayed-score
                })
            )
            (ok decayed-score)
        )
        ERR-CONSULTANT-NOT-FOUND
    )
)

;; Set authorized oracle (owner only)
(define-public (set-oracle (new-oracle principal))
    (begin
        (asserts! (is-owner) ERR-NOT-AUTHORIZED)
        (var-set authorized-oracle new-oracle)
        (ok true)
    )
)

;; Deactivate consultant (owner or self)
(define-public (deactivate-consultant (consultant-addr principal))
    (begin
        (asserts! (or (is-owner) (is-eq tx-sender consultant-addr)) ERR-NOT-AUTHORIZED)
        (match (map-get? consultants consultant-addr)
            consultant-data
            (begin
                (map-set consultants consultant-addr
                    (merge consultant-data { is-active: false })
                )
                (ok true)
            )
            ERR-CONSULTANT-NOT-FOUND
        )
    )
)

;; ========================================
;; READ-ONLY FUNCTIONS
;; ========================================

;; Get consultant profile
(define-read-only (get-consultant (consultant-addr principal))
    (map-get? consultants consultant-addr)
)

;; Get consultant score with time decay applied
(define-read-only (get-consultant-score (consultant-addr principal))
    (match (map-get? consultants consultant-addr)
        consultant-data
        (ok (apply-time-decay
            (get composite-score consultant-data)
            (get last-activity-block consultant-data)))
        ERR-CONSULTANT-NOT-FOUND
    )
)

;; Get project details
(define-read-only (get-project (project-id uint))
    (map-get? projects project-id)
)

;; Get consultant expertise in specific industry
(define-read-only (get-expertise (consultant-addr principal) (industry (string-ascii 50)))
    (map-get? consultant-expertise { consultant: consultant-addr, industry: industry })
)

;; Get portfolio item
(define-read-only (get-portfolio-item (consultant-addr principal) (project-id uint))
    (map-get? portfolio-items { consultant: consultant-addr, project-id: project-id })
)

;; Get client-consultant relationship
(define-read-only (get-client-relationship (client-addr principal) (consultant-addr principal))
    (map-get? client-projects { client: client-addr, consultant: consultant-addr })
)

;; Get success rate percentage (0-100)
(define-read-only (get-success-rate (consultant-addr principal))
    (match (map-get? consultants consultant-addr)
        consultant-data
        (ok (if (is-eq (get total-projects consultant-data) u0)
            u50
            (/ (* (get successful-projects consultant-data) u100) (get total-projects consultant-data))
        ))
        ERR-CONSULTANT-NOT-FOUND
    )
)

;; Get average rating (1-5 scale, returns x10 for precision)
(define-read-only (get-average-rating (consultant-addr principal))
    (match (map-get? consultants consultant-addr)
        consultant-data
        (ok (if (is-eq (get total-ratings consultant-data) u0)
            u30  ;; 3.0 default
            (/ (* (get rating-sum consultant-data) u10) (get total-ratings consultant-data))
        ))
        ERR-CONSULTANT-NOT-FOUND
    )
)

;; Get total number of consultants
(define-read-only (get-total-consultants)
    (var-get total-consultants)
)

;; Get next project ID
(define-read-only (get-next-project-id)
    (var-get next-project-id)
)

;; Get current oracle address
(define-read-only (get-oracle)
    (var-get authorized-oracle)
)

;; Check if consultant is active
(define-read-only (is-consultant-active (consultant-addr principal))
    (match (map-get? consultants consultant-addr)
        consultant-data (get is-active consultant-data)
        false
    )
)

;; Calculate score breakdown for transparency
(define-read-only (get-score-breakdown (consultant-addr principal))
    (match (map-get? consultants consultant-addr)
        consultant-data
        (let (
            (success-rate (calculate-success-rate
                (get successful-projects consultant-data)
                (get total-projects consultant-data)))
            (satisfaction (calculate-satisfaction
                (get rating-sum consultant-data)
                (get total-ratings consultant-data)))
        )
            (ok {
                success-rate: success-rate,
                satisfaction: satisfaction,
                weighted-success: (/ (* success-rate WEIGHT-SUCCESS-RATE) u100),
                weighted-satisfaction: (/ (* satisfaction WEIGHT-SATISFACTION) u100),
                composite: (get composite-score consultant-data)
            })
        )
        ERR-CONSULTANT-NOT-FOUND
    )
)
