;; Wellness Resource Library
;; Manages curated meditation resources, community contributions, and educational materials

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-invalid-input (err u203))
(define-constant err-already-exists (err u204))
(define-constant err-not-approved (err u205))

;; Data Variables
(define-data-var resource-id-counter uint u0)
(define-data-var collection-id-counter uint u0)
(define-data-var category-counter uint u0)

;; Data Maps

;; Resource categories
(define-map categories
  uint
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    resource-count: uint,
    curator: principal
  }
)

;; Resources
(define-map resources
  uint
  {
    title: (string-ascii 150),
    description: (string-ascii 300),
    content-type: (string-ascii 50),
    category-id: uint,
    contributor: principal,
    url: (string-ascii 200),
    duration-minutes: uint,
    difficulty-level: uint,
    created-at: uint,
    updated-at: uint,
    approved: bool,
    featured: bool
  }
)

;; Resource collections
(define-map collections
  uint
  {
    name: (string-ascii 100),
    description: (string-ascii 250),
    creator: principal,
    resource-count: uint,
    public: bool,
    created-at: uint
  }
)

;; Collection resources
(define-map collection-resources
  { collection-id: uint, resource-id: uint }
  {
    added-at: uint,
    order: uint
  }
)

;; Resource ratings
(define-map resource-ratings
  { resource-id: uint, user: principal }
  {
    rating: uint,
    review: (string-ascii 300),
    helpful-count: uint,
    rated-at: uint
  }
)

;; Resource statistics
(define-map resource-stats
  uint
  {
    view-count: uint,
    download-count: uint,
    rating-sum: uint,
    rating-count: uint,
    share-count: uint,
    completion-count: uint
  }
)

;; User favorites
(define-map user-favorites
  { user: principal, resource-id: uint }
  {
    favorited-at: uint
  }
)

;; User resource progress
(define-map user-progress
  { user: principal, resource-id: uint }
  {
    started-at: uint,
    completed-at: uint,
    progress-percentage: uint,
    last-accessed: uint
  }
)

;; User contributions
(define-map contributor-stats
  principal
  {
    total-contributions: uint,
    approved-contributions: uint,
    total-views: uint,
    average-rating: uint,
    contributor-level: uint
  }
)

;; Resource tags
(define-map resource-tags
  { resource-id: uint, tag: (string-ascii 30) }
  {
    added-at: uint
  }
)

;; Read-only functions

(define-read-only (get-resource (resource-id uint))
  (map-get? resources resource-id)
)

(define-read-only (get-category (category-id uint))
  (map-get? categories category-id)
)

(define-read-only (get-collection (collection-id uint))
  (map-get? collections collection-id)
)

(define-read-only (get-resource-stats (resource-id uint))
  (map-get? resource-stats resource-id)
)

(define-read-only (get-user-rating (resource-id uint) (user principal))
  (map-get? resource-ratings { resource-id: resource-id, user: user })
)

(define-read-only (get-user-progress (user principal) (resource-id uint))
  (map-get? user-progress { user: user, resource-id: resource-id })
)

(define-read-only (is-favorited (user principal) (resource-id uint))
  (is-some (map-get? user-favorites { user: user, resource-id: resource-id }))
)

(define-read-only (get-contributor-stats (contributor principal))
  (map-get? contributor-stats contributor)
)

(define-read-only (get-resource-count)
  (var-get resource-id-counter)
)

(define-read-only (get-average-rating (resource-id uint))
  (match (map-get? resource-stats resource-id)
    stats (if (> (get rating-count stats) u0)
      (some (/ (get rating-sum stats) (get rating-count stats)))
      none
    )
    none
  )
)

;; Public functions

;; Create a category
(define-public (create-category (name (string-ascii 50)) (description (string-ascii 200)))
  (let
    (
      (category-id (+ (var-get category-counter) u1))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set category-counter category-id)
    (ok (map-set categories category-id
      {
        name: name,
        description: description,
        resource-count: u0,
        curator: tx-sender
      }
    ))
  )
)

;; Submit a new resource
(define-public (submit-resource
  (title (string-ascii 150))
  (description (string-ascii 300))
  (content-type (string-ascii 50))
  (category-id uint)
  (url (string-ascii 200))
  (duration-minutes uint)
  (difficulty-level uint)
)
  (let
    (
      (resource-id (+ (var-get resource-id-counter) u1))
      (category (unwrap! (map-get? categories category-id) err-not-found))
    )
    (asserts! (<= difficulty-level u5) err-invalid-input)
    (var-set resource-id-counter resource-id)
    (map-set resources resource-id
      {
        title: title,
        description: description,
        content-type: content-type,
        category-id: category-id,
        contributor: tx-sender,
        url: url,
        duration-minutes: duration-minutes,
        difficulty-level: difficulty-level,
        created-at: stacks-block-height,
        updated-at: stacks-block-height,
        approved: false,
        featured: false
      }
    )
    (map-set resource-stats resource-id
      {
        view-count: u0,
        download-count: u0,
        rating-sum: u0,
        rating-count: u0,
        share-count: u0,
        completion-count: u0
      }
    )
    (unwrap! (update-contributor-stats tx-sender) err-unauthorized)
    (ok resource-id)
  )
)

;; Approve a resource
(define-public (approve-resource (resource-id uint))
  (let
    (
      (resource (unwrap! (map-get? resources resource-id) err-not-found))
      (contributor (get contributor resource))
      (contributor-data (default-to
        { total-contributions: u0, approved-contributions: u0, total-views: u0, average-rating: u0, contributor-level: u1 }
        (map-get? contributor-stats contributor)
      ))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set resources resource-id (merge resource { approved: true }))
    (ok (map-set contributor-stats contributor
      (merge contributor-data { approved-contributions: (+ (get approved-contributions contributor-data) u1) })
    ))
  )
)

;; Create a collection
(define-public (create-collection
  (name (string-ascii 100))
  (description (string-ascii 250))
  (public bool)
)
  (let
    (
      (collection-id (+ (var-get collection-id-counter) u1))
    )
    (var-set collection-id-counter collection-id)
    (ok (map-set collections collection-id
      {
        name: name,
        description: description,
        creator: tx-sender,
        resource-count: u0,
        public: public,
        created-at: stacks-block-height
      }
    ))
  )
)

;; Add resource to collection
(define-public (add-to-collection (collection-id uint) (resource-id uint))
  (let
    (
      (collection (unwrap! (map-get? collections collection-id) err-not-found))
      (resource (unwrap! (map-get? resources resource-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator collection)) err-unauthorized)
    (asserts! (get approved resource) err-not-approved)
    (map-set collection-resources
      { collection-id: collection-id, resource-id: resource-id }
      {
        added-at: stacks-block-height,
        order: (get resource-count collection)
      }
    )
    (ok (map-set collections collection-id
      (merge collection { resource-count: (+ (get resource-count collection) u1) })
    ))
  )
)

;; Rate a resource
(define-public (rate-resource (resource-id uint) (rating uint) (review (string-ascii 300)))
  (let
    (
      (resource (unwrap! (map-get? resources resource-id) err-not-found))
      (stats (unwrap! (map-get? resource-stats resource-id) err-not-found))
    )
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-input)
    (asserts! (get approved resource) err-not-approved)
    (map-set resource-ratings
      { resource-id: resource-id, user: tx-sender }
      {
        rating: rating,
        review: review,
        helpful-count: u0,
        rated-at: stacks-block-height
      }
    )
    (ok (map-set resource-stats resource-id
      {
        view-count: (get view-count stats),
        download-count: (get download-count stats),
        rating-sum: (+ (get rating-sum stats) rating),
        rating-count: (+ (get rating-count stats) u1),
        share-count: (get share-count stats),
        completion-count: (get completion-count stats)
      }
    ))
  )
)

;; Record resource view
(define-public (record-view (resource-id uint))
  (let
    (
      (stats (unwrap! (map-get? resource-stats resource-id) err-not-found))
    )
    (ok (map-set resource-stats resource-id
      (merge stats { view-count: (+ (get view-count stats) u1) })
    ))
  )
)

;; Record resource download
(define-public (record-download (resource-id uint))
  (let
    (
      (stats (unwrap! (map-get? resource-stats resource-id) err-not-found))
    )
    (ok (map-set resource-stats resource-id
      (merge stats { download-count: (+ (get download-count stats) u1) })
    ))
  )
)

;; Add to favorites
(define-public (add-to-favorites (resource-id uint))
  (let
    (
      (resource (unwrap! (map-get? resources resource-id) err-not-found))
    )
    (asserts! (not (is-favorited tx-sender resource-id)) err-already-exists)
    (ok (map-set user-favorites
      { user: tx-sender, resource-id: resource-id }
      { favorited-at: stacks-block-height }
    ))
  )
)

;; Update user progress
(define-public (update-progress (resource-id uint) (progress-percentage uint) (completed bool))
  (let
    (
      (resource (unwrap! (map-get? resources resource-id) err-not-found))
      (stats (unwrap! (map-get? resource-stats resource-id) err-not-found))
      (existing-progress (map-get? user-progress { user: tx-sender, resource-id: resource-id }))
    )
    (asserts! (<= progress-percentage u100) err-invalid-input)
    (map-set user-progress
      { user: tx-sender, resource-id: resource-id }
      {
        started-at: (match existing-progress
          progress (get started-at progress)
          stacks-block-height
        ),
        completed-at: (if completed stacks-block-height u0),
        progress-percentage: progress-percentage,
        last-accessed: stacks-block-height
      }
    )
    (if (and completed (is-none existing-progress))
      (ok (map-set resource-stats resource-id
        (merge stats { completion-count: (+ (get completion-count stats) u1) })
      ))
      (ok true)
    )
  )
)

;; Add tag to resource
(define-public (add-resource-tag (resource-id uint) (tag (string-ascii 30)))
  (let
    (
      (resource (unwrap! (map-get? resources resource-id) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get contributor resource)) (is-eq tx-sender contract-owner)) err-unauthorized)
    (ok (map-set resource-tags
      { resource-id: resource-id, tag: tag }
      { added-at: stacks-block-height }
    ))
  )
)

;; Feature a resource
(define-public (feature-resource (resource-id uint))
  (let
    (
      (resource (unwrap! (map-get? resources resource-id) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get approved resource) err-not-approved)
    (ok (map-set resources resource-id
      (merge resource { featured: true })
    ))
  )
)

;; Update contributor stats
(define-public (update-contributor-stats (contributor principal))
  (let
    (
      (current-stats (default-to
        { total-contributions: u0, approved-contributions: u0, total-views: u0, average-rating: u0, contributor-level: u1 }
        (map-get? contributor-stats contributor)
      ))
    )
    (ok (map-set contributor-stats contributor
      (merge current-stats { total-contributions: (+ (get total-contributions current-stats) u1) })
    ))
  )
)

;; Share resource
(define-public (share-resource (resource-id uint))
  (let
    (
      (stats (unwrap! (map-get? resource-stats resource-id) err-not-found))
    )
    (ok (map-set resource-stats resource-id
      (merge stats { share-count: (+ (get share-count stats) u1) })
    ))
  )
)

