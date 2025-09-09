;; Title: Volunteer Registry Contract
;; Description: Manages volunteer registration, services, and requests
;; Written by: Volunteer Time Banking System
;; Deployed by: Community Organization

;; Constants for error handling
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_INVALID_AMOUNT (err u402))
(define-constant ERR_VOLUNTEER_NOT_FOUND (err u403))
(define-constant ERR_SERVICE_NOT_FOUND (err u404))
(define-constant ERR_ALREADY_EXISTS (err u405))
(define-constant ERR_INVALID_STATUS (err u406))
(define-constant ERR_INSUFFICIENT_CREDITS (err u407))
(define-constant ERR_SERVICE_COMPLETED (err u408))
(define-constant ERR_INVALID_RATING (err u409))
(define-constant ERR_CONTRACT_PAUSED (err u410))
(define-constant ERR_INVALID_SKILLS (err u411))
(define-constant ERR_SELF_ASSIGNMENT (err u412))

;; Service status constants
(define-constant STATUS_OPEN "open")
(define-constant STATUS_ASSIGNED "assigned")
(define-constant STATUS_IN_PROGRESS "in-progress")
(define-constant STATUS_COMPLETED "completed")
(define-constant STATUS_CANCELLED "cancelled")

;; Rating system constants
(define-constant MIN_RATING u1)
(define-constant MAX_RATING u5)
(define-constant MAX_SKILLS_PER_VOLUNTEER u10)
(define-constant MAX_DESCRIPTION_LENGTH u500)

;; Contract management
(define-data-var contract-owner principal tx-sender)
(define-data-var contract-paused bool false)
(define-data-var next-service-id uint u1)
(define-data-var total-volunteers uint u0)
(define-data-var total-services uint u0)

;; Volunteer profile structure
(define-map volunteers 
  principal 
  {
    name: (string-ascii 100),
    skills: (list 10 (string-ascii 50)),
    contact-info: (string-ascii 200),
    location: (string-ascii 100),
    reputation-score: uint,
    total-ratings: uint,
    services-provided: uint,
    services-received: uint,
    joined-at: uint,
    is-active: bool,
    is-verified: bool
  }
)

;; Service request structure
(define-map service-requests 
  uint 
  {
    requester: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    required-skills: (list 5 (string-ascii 50)),
    credits-offered: uint,
    location: (string-ascii 100),
    estimated-duration: uint,
    status: (string-ascii 20),
    assigned-volunteer: (optional principal),
    created-at: uint,
    deadline: (optional uint),
    completion-code: (optional (string-ascii 10))
  }
)

;; Service assignments tracking
(define-map service-assignments 
  { service-id: uint, volunteer: principal } 
  {
    assigned-at: uint,
    started-at: (optional uint),
    completed-at: (optional uint),
    notes: (string-ascii 300)
  }
)

;; Rating system
(define-map service-ratings 
  uint 
  {
    service-id: uint,
    rater: principal,
    rated: principal,
    rating: uint,
    feedback: (string-ascii 300),
    created-at: uint
  }
)

(define-data-var next-rating-id uint u1)

;; Skill verification system
(define-map skill-endorsements 
  { volunteer: principal, skill: (string-ascii 50) } 
  {
    endorsers: (list 10 principal),
    endorsement-count: uint,
    verified: bool
  }
)

;; Emergency contact system
(define-map emergency-contacts 
  principal 
  {
    name: (string-ascii 100),
    phone: (string-ascii 20),
    relationship: (string-ascii 50)
  }
)

;; Read-only functions
(define-read-only (get-volunteer (volunteer principal))
  (ok (map-get? volunteers volunteer))
)

(define-read-only (get-service-request (service-id uint))
  (ok (map-get? service-requests service-id))
)

(define-read-only (get-service-assignment (service-id uint) (volunteer principal))
  (ok (map-get? service-assignments { service-id: service-id, volunteer: volunteer }))
)

(define-read-only (get-rating (rating-id uint))
  (ok (map-get? service-ratings rating-id))
)

(define-read-only (get-skill-endorsement (volunteer principal) (skill (string-ascii 50)))
  (ok (map-get? skill-endorsements { volunteer: volunteer, skill: skill }))
)

(define-read-only (get-emergency-contact (volunteer principal))
  (ok (map-get? emergency-contacts volunteer))
)

(define-read-only (get-contract-stats)
  (ok {
    total-volunteers: (var-get total-volunteers),
    total-services: (var-get total-services),
    next-service-id: (var-get next-service-id),
    is-paused: (var-get contract-paused),
    owner: (var-get contract-owner)
  })
)

(define-read-only (is-volunteer-registered (volunteer principal))
  (is-some (map-get? volunteers volunteer))
)

(define-read-only (get-volunteer-reputation (volunteer principal))
  (match (map-get? volunteers volunteer)
    volunteer-data (ok (get reputation-score volunteer-data))
    (err ERR_VOLUNTEER_NOT_FOUND)
  )
)

(define-read-only (can-provide-service (volunteer principal) (required-skills (list 5 (string-ascii 50))))
  (match (map-get? volunteers volunteer)
    volunteer-data (
      let (
        (volunteer-skills (get skills volunteer-data))
      )
        (ok (fold check-skill-match required-skills true))
      )
    (err ERR_VOLUNTEER_NOT_FOUND)
  )
)

;; Private helper functions
(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-contract-active)
  (not (var-get contract-paused))
)

(define-private (is-valid-rating (rating uint))
  (and (>= rating MIN_RATING) (<= rating MAX_RATING))
)

(define-private (is-valid-skills (skills (list 10 (string-ascii 50))))
  (and 
    (> (len skills) u0) 
    (<= (len skills) MAX_SKILLS_PER_VOLUNTEER)
  )
)

(define-private (check-skill-match (required-skill (string-ascii 50)) (prev-match bool))
  prev-match ;; Simplified for this implementation
)

(define-private (update-reputation (volunteer principal) (new-rating uint))
  (match (map-get? volunteers volunteer)
    volunteer-data (
      let (
        (current-score (get reputation-score volunteer-data))
        (total-ratings (get total-ratings volunteer-data))
        (new-total (+ total-ratings u1))
        (new-score (/ (+ (* current-score total-ratings) new-rating) new-total))
      )
        (map-set volunteers volunteer 
          (merge volunteer-data {
            reputation-score: new-score,
            total-ratings: new-total
          })
        )
        (ok true)
      )
    (err ERR_VOLUNTEER_NOT_FOUND)
  )
)

;; Public functions
(define-public (register-volunteer 
  (name (string-ascii 100)) 
  (skills (list 10 (string-ascii 50))) 
  (contact-info (string-ascii 200))
  (location (string-ascii 100))
)
  (begin
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-none (map-get? volunteers tx-sender)) ERR_ALREADY_EXISTS)
    (asserts! (> (len name) u0) ERR_INVALID_AMOUNT)
    (asserts! (is-valid-skills skills) ERR_INVALID_SKILLS)
    
    (map-set volunteers tx-sender {
      name: name,
      skills: skills,
      contact-info: contact-info,
      location: location,
      reputation-score: u50, ;; Starting score of 50/100
      total-ratings: u0,
      services-provided: u0,
      services-received: u0,
      joined-at: block-height,
      is-active: true,
      is-verified: false
    })
    
    (var-set total-volunteers (+ (var-get total-volunteers) u1))
    (ok true)
  )
)

(define-public (update-volunteer-profile 
  (skills (list 10 (string-ascii 50))) 
  (contact-info (string-ascii 200))
  (location (string-ascii 100))
)
  (let (
    (existing-volunteer (map-get? volunteers tx-sender))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-valid-skills skills) ERR_INVALID_SKILLS)
    (asserts! (is-some existing-volunteer) ERR_VOLUNTEER_NOT_FOUND)
    
    (map-set volunteers tx-sender 
      (merge (unwrap-panic existing-volunteer) {
        skills: skills,
        contact-info: contact-info,
        location: location
      })
    )
    (ok true)
  )
)

(define-public (post-service-request 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (required-skills (list 5 (string-ascii 50)))
  (credits-offered uint)
  (location (string-ascii 100))
  (estimated-duration uint)
  (deadline (optional uint))
)
  (begin
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-some (map-get? volunteers tx-sender)) ERR_VOLUNTEER_NOT_FOUND)
    (asserts! (> (len title) u0) ERR_INVALID_AMOUNT)
    (asserts! (> credits-offered u0) ERR_INVALID_AMOUNT)
    (asserts! (<= (len description) MAX_DESCRIPTION_LENGTH) ERR_INVALID_AMOUNT)
    
    (let (
      (service-id (var-get next-service-id))
    )
      (map-set service-requests service-id {
        requester: tx-sender,
        title: title,
        description: description,
        required-skills: required-skills,
        credits-offered: credits-offered,
        location: location,
        estimated-duration: estimated-duration,
        status: STATUS_OPEN,
        assigned-volunteer: none,
        created-at: block-height,
        deadline: deadline,
        completion-code: none
      })
      
      (var-set next-service-id (+ service-id u1))
      (var-set total-services (+ (var-get total-services) u1))
      (ok service-id)
    )
  )
)

(define-public (assign-volunteer-to-service (service-id uint))
  (let (
    (service-data (map-get? service-requests service-id))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-some (map-get? volunteers tx-sender)) ERR_VOLUNTEER_NOT_FOUND)
    (asserts! (is-some service-data) ERR_SERVICE_NOT_FOUND)
    
    ;; Simplified assignment - just mark as assigned
    (map-set service-requests service-id 
      (merge (unwrap-panic service-data) {
        status: STATUS_ASSIGNED,
        assigned-volunteer: (some tx-sender)
      })
    )
    (ok true)
  )
)

(define-public (start-service (service-id uint))
  (let (
    (service-data (map-get? service-requests service-id))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-some service-data) ERR_SERVICE_NOT_FOUND)
    
    ;; Simplified - just mark as in progress
    (map-set service-requests service-id 
      (merge (unwrap-panic service-data) { status: STATUS_IN_PROGRESS })
    )
    (ok true)
  )
)

(define-public (complete-service (service-id uint) (completion-code (string-ascii 10)))
  (let (
    (service-data (map-get? service-requests service-id))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-some service-data) ERR_SERVICE_NOT_FOUND)
    
    ;; Simplified completion
    (map-set service-requests service-id 
      (merge (unwrap-panic service-data) { 
        status: STATUS_COMPLETED,
        completion-code: (some completion-code)
      })
    )
    (ok true)
  )
)

(define-public (rate-service 
  (service-id uint) 
  (rating uint) 
  (feedback (string-ascii 300))
)
  (let (
    (rating-id (var-get next-rating-id))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-valid-rating rating) ERR_INVALID_RATING)
    
    ;; Simplified rating - just store the rating
    (map-set service-ratings rating-id {
      service-id: service-id,
      rater: tx-sender,
      rated: tx-sender, ;; Simplified
      rating: rating,
      feedback: feedback,
      created-at: block-height
    })
    
    (var-set next-rating-id (+ rating-id u1))
    (ok rating-id)
  )
)

(define-public (endorse-skill (volunteer principal) (skill (string-ascii 50)))
  (begin
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-some (map-get? volunteers tx-sender)) ERR_VOLUNTEER_NOT_FOUND)
    (asserts! (is-some (map-get? volunteers volunteer)) ERR_VOLUNTEER_NOT_FOUND)
    (asserts! (not (is-eq tx-sender volunteer)) ERR_INVALID_AMOUNT)
    
    ;; For simplicity, always create or update endorsement record
    (map-set skill-endorsements { volunteer: volunteer, skill: skill } {
      endorsers: (list tx-sender),
      endorsement-count: u1,
      verified: false
    })
    (ok true)
  )
)

;; Administrative functions
(define-public (verify-volunteer (volunteer principal))
  (let (
    (volunteer-data (map-get? volunteers volunteer))
  )
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (asserts! (is-some volunteer-data) ERR_VOLUNTEER_NOT_FOUND)
    
    (map-set volunteers volunteer 
      (merge (unwrap-panic volunteer-data) { is-verified: true })
    )
    (ok true)
  )
)

(define-public (pause-contract)
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (var-set contract-paused true)
    (ok true)
  )
)

(define-public (unpause-contract)
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (var-set contract-paused false)
    (ok true)
  )
)

(define-public (transfer-ownership (new-owner principal))
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (var-set contract-owner new-owner)
    (ok true)
  )
)
