;; Mindfulness Program Manager
;; Manages meditation instructor certification, session scheduling, progress tracking, and wellness programs

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-session-full (err u105))
(define-constant err-already-registered (err u106))
(define-constant err-not-certified (err u107))
(define-constant err-expired (err u108))

;; Data Variables
(define-data-var session-counter uint u0)
(define-data-var resource-counter uint u0)
(define-data-var training-program-counter uint u0)

;; Data Maps

;; Instructor certifications
(define-map instructors
  principal
  {
    certified: bool,
    certification-level: uint,
    certification-date: uint,
    expiry-date: uint,
    sessions-taught: uint,
    rating: uint,
    specializations: (string-ascii 100)
  }
)

;; Training programs
(define-map training-programs
  uint
  {
    name: (string-ascii 100),
    instructor: principal,
    duration-days: uint,
    participants: uint,
    max-participants: uint,
    start-date: uint,
    completed: bool
  }
)

;; Training enrollments
(define-map training-enrollments
  { program-id: uint, participant: principal }
  {
    enrolled-date: uint,
    progress: uint,
    completed: bool,
    completion-date: uint
  }
)

;; Meditation sessions
(define-map sessions
  uint
  {
    title: (string-ascii 100),
    instructor: principal,
    scheduled-time: uint,
    duration-minutes: uint,
    max-participants: uint,
    current-participants: uint,
    session-type: (string-ascii 50),
    completed: bool,
    rating: uint
  }
)

;; Session registrations
(define-map session-registrations
  { session-id: uint, participant: principal }
  {
    registered-at: uint,
    attended: bool,
    feedback-rating: uint,
    notes: (string-ascii 200)
  }
)

;; Participant progress tracking
(define-map participant-progress
  principal
  {
    total-sessions: uint,
    total-minutes: uint,
    current-streak: uint,
    longest-streak: uint,
    last-practice-date: uint,
    wellness-score: uint,
    achievements: uint
  }
)

;; Wellness assessments
(define-map wellness-assessments
  { participant: principal, timestamp: uint }
  {
    stress-level: uint,
    focus-level: uint,
    mood-score: uint,
    energy-level: uint,
    sleep-quality: uint,
    notes: (string-ascii 200)
  }
)

;; Resource library
(define-map resources
  uint
  {
    title: (string-ascii 100),
    description: (string-ascii 200),
    resource-type: (string-ascii 50),
    contributor: principal,
    access-level: uint,
    rating: uint,
    download-count: uint,
    created-at: uint
  }
)

;; Read-only functions

(define-read-only (get-instructor (instructor principal))
  (map-get? instructors instructor)
)

(define-read-only (get-session (session-id uint))
  (map-get? sessions session-id)
)

(define-read-only (get-training-program (program-id uint))
  (map-get? training-programs program-id)
)

(define-read-only (get-participant-progress (participant principal))
  (map-get? participant-progress participant)
)

(define-read-only (get-session-registration (session-id uint) (participant principal))
  (map-get? session-registrations { session-id: session-id, participant: participant })
)

(define-read-only (get-resource (resource-id uint))
  (map-get? resources resource-id)
)

(define-read-only (is-instructor-certified (instructor principal))
  (match (map-get? instructors instructor)
    instructor-data (get certified instructor-data)
    false
  )
)

(define-read-only (get-session-count)
  (var-get session-counter)
)

(define-read-only (get-wellness-assessment (participant principal) (timestamp uint))
  (map-get? wellness-assessments { participant: participant, timestamp: timestamp })
)

;; Public functions

;; Certify an instructor
(define-public (certify-instructor (instructor principal) (level uint) (validity-blocks uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= level u1) (<= level u5)) err-invalid-input)
    (ok (map-set instructors instructor
      {
        certified: true,
        certification-level: level,
        certification-date: stacks-block-height,
        expiry-date: (+ stacks-block-height validity-blocks),
        sessions-taught: u0,
        rating: u50,
        specializations: ""
      }
    ))
  )
)

;; Renew instructor certification
(define-public (renew-certification (instructor principal) (validity-blocks uint))
  (let
    (
      (instructor-data (unwrap! (map-get? instructors instructor) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set instructors instructor
      (merge instructor-data { expiry-date: (+ stacks-block-height validity-blocks) })
    ))
  )
)

;; Create a training program
(define-public (create-training-program (name (string-ascii 100)) (duration-days uint) (max-participants uint) (start-date uint))
  (let
    (
      (program-id (+ (var-get training-program-counter) u1))
    )
    (asserts! (is-instructor-certified tx-sender) err-not-certified)
    (asserts! (> max-participants u0) err-invalid-input)
    (var-set training-program-counter program-id)
    (ok (map-set training-programs program-id
      {
        name: name,
        instructor: tx-sender,
        duration-days: duration-days,
        participants: u0,
        max-participants: max-participants,
        start-date: start-date,
        completed: false
      }
    ))
  )
)

;; Enroll in training program
(define-public (enroll-in-training (program-id uint))
  (let
    (
      (program (unwrap! (map-get? training-programs program-id) err-not-found))
    )
    (asserts! (< (get participants program) (get max-participants program)) err-session-full)
    (asserts! (is-none (map-get? training-enrollments { program-id: program-id, participant: tx-sender })) err-already-registered)
    (map-set training-enrollments 
      { program-id: program-id, participant: tx-sender }
      {
        enrolled-date: stacks-block-height,
        progress: u0,
        completed: false,
        completion-date: u0
      }
    )
    (ok (map-set training-programs program-id
      (merge program { participants: (+ (get participants program) u1) })
    ))
  )
)

;; Schedule a meditation session
(define-public (schedule-session 
  (title (string-ascii 100))
  (scheduled-time uint)
  (duration-minutes uint)
  (max-participants uint)
  (session-type (string-ascii 50))
)
  (let
    (
      (session-id (+ (var-get session-counter) u1))
    )
    (asserts! (is-instructor-certified tx-sender) err-not-certified)
    (asserts! (and (> duration-minutes u0) (> max-participants u0)) err-invalid-input)
    (var-set session-counter session-id)
    (ok (map-set sessions session-id
      {
        title: title,
        instructor: tx-sender,
        scheduled-time: scheduled-time,
        duration-minutes: duration-minutes,
        max-participants: max-participants,
        current-participants: u0,
        session-type: session-type,
        completed: false,
        rating: u0
      }
    ))
  )
)

;; Register for a session
(define-public (register-for-session (session-id uint))
  (let
    (
      (session (unwrap! (map-get? sessions session-id) err-not-found))
    )
    (asserts! (< (get current-participants session) (get max-participants session)) err-session-full)
    (asserts! (is-none (map-get? session-registrations { session-id: session-id, participant: tx-sender })) err-already-registered)
    (map-set session-registrations
      { session-id: session-id, participant: tx-sender }
      {
        registered-at: stacks-block-height,
        attended: false,
        feedback-rating: u0,
        notes: ""
      }
    )
    (ok (map-set sessions session-id
      (merge session { current-participants: (+ (get current-participants session) u1) })
    ))
  )
)

;; Mark session attendance
(define-public (mark-attendance (session-id uint) (participant principal))
  (let
    (
      (session (unwrap! (map-get? sessions session-id) err-not-found))
      (registration (unwrap! (map-get? session-registrations { session-id: session-id, participant: participant }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get instructor session)) err-unauthorized)
    (map-set session-registrations
      { session-id: session-id, participant: participant }
      (merge registration { attended: true })
    )
    (unwrap! (update-participant-progress participant (get duration-minutes session)) err-unauthorized)
    (ok true)
  )
)

;; Complete a session
(define-public (complete-session (session-id uint))
  (let
    (
      (session (unwrap! (map-get? sessions session-id) err-not-found))
      (instructor-data (unwrap! (map-get? instructors tx-sender) err-not-found))
    )
    (asserts! (is-eq tx-sender (get instructor session)) err-unauthorized)
    (map-set sessions session-id (merge session { completed: true }))
    (ok (map-set instructors tx-sender
      (merge instructor-data { sessions-taught: (+ (get sessions-taught instructor-data) u1) })
    ))
  )
)

;; Track participant progress
(define-public (update-participant-progress (participant principal) (minutes uint))
  (let
    (
      (current-progress (default-to 
        { total-sessions: u0, total-minutes: u0, current-streak: u0, longest-streak: u0, last-practice-date: u0, wellness-score: u50, achievements: u0 }
        (map-get? participant-progress participant)
      ))
      (new-streak (if (is-eq (get last-practice-date current-progress) (- stacks-block-height u1))
        (+ (get current-streak current-progress) u1)
        u1
      ))
    )
    (ok (map-set participant-progress participant
      {
        total-sessions: (+ (get total-sessions current-progress) u1),
        total-minutes: (+ (get total-minutes current-progress) minutes),
        current-streak: new-streak,
        longest-streak: (if (> new-streak (get longest-streak current-progress)) new-streak (get longest-streak current-progress)),
        last-practice-date: stacks-block-height,
        wellness-score: (get wellness-score current-progress),
        achievements: (get achievements current-progress)
      }
    ))
  )
)

;; Submit wellness assessment
(define-public (submit-wellness-assessment 
  (stress-level uint)
  (focus-level uint)
  (mood-score uint)
  (energy-level uint)
  (sleep-quality uint)
  (notes (string-ascii 200))
)
  (begin
    (asserts! (and (<= stress-level u10) (<= focus-level u10) (<= mood-score u10) (<= energy-level u10) (<= sleep-quality u10)) err-invalid-input)
    (ok (map-set wellness-assessments
      { participant: tx-sender, timestamp: stacks-block-height }
      {
        stress-level: stress-level,
        focus-level: focus-level,
        mood-score: mood-score,
        energy-level: energy-level,
        sleep-quality: sleep-quality,
        notes: notes
      }
    ))
  )
)

;; Add resource to library
(define-public (add-resource 
  (title (string-ascii 100))
  (description (string-ascii 200))
  (resource-type (string-ascii 50))
  (access-level uint)
)
  (let
    (
      (resource-id (+ (var-get resource-counter) u1))
    )
    (asserts! (is-instructor-certified tx-sender) err-not-certified)
    (var-set resource-counter resource-id)
    (ok (map-set resources resource-id
      {
        title: title,
        description: description,
        resource-type: resource-type,
        contributor: tx-sender,
        access-level: access-level,
        rating: u0,
        download-count: u0,
        created-at: stacks-block-height
      }
    ))
  )
)

;; Rate a resource
(define-public (rate-resource (resource-id uint) (rating uint))
  (let
    (
      (resource (unwrap! (map-get? resources resource-id) err-not-found))
    )
    (asserts! (<= rating u5) err-invalid-input)
    (ok (map-set resources resource-id
      (merge resource { rating: rating })
    ))
  )
)

;; Increment resource download count
(define-public (download-resource (resource-id uint))
  (let
    (
      (resource (unwrap! (map-get? resources resource-id) err-not-found))
    )
    (ok (map-set resources resource-id
      (merge resource { download-count: (+ (get download-count resource) u1) })
    ))
  )
)

