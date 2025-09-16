;; EventChain: Decentralized Event Management and Ticketing Platform Contract
;; A comprehensive blockchain-based solution for secure event creation, ticket distribution,
;; ownership management, and attendance verification. This platform enables event organizers
;; to create and manage events while providing attendees with secure, transferable, and
;; verifiable digital tickets. Features include automated payment processing, secondary
;; market functionality, cryptographic ticket validation, and real-time attendance tracking.

;; Error constants for validation and access control
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-EVENT-NOT-FOUND (err u101))
(define-constant ERR-TICKET-NOT-FOUND (err u102))
(define-constant ERR-EVENT-EXPIRED (err u103))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u104))
(define-constant ERR-TICKETS-SOLD-OUT (err u105))
(define-constant ERR-TICKET-ALREADY-USED (err u106))
(define-constant ERR-EVENT-ALREADY-EXISTS (err u107))
(define-constant ERR-INVALID-PRICE-RANGE (err u108))
(define-constant ERR-INVALID-DATE (err u109))
(define-constant ERR-INVALID-QUANTITY (err u110))
(define-constant ERR-NOT-AVAILABLE-FOR-SALE (err u111))
(define-constant ERR-SELF-TRANSFER-PROHIBITED (err u112))
(define-constant ERR-ALREADY-CHECKED-IN (err u113))
(define-constant ERR-INVALID-INPUT (err u114))

;; System configuration constants
(define-constant max-ticket-price u1000000000)
(define-constant max-tickets-per-purchase u100)
(define-constant max-title-length u100)
(define-constant max-description-length u500)
(define-constant max-venue-length u100)
(define-constant auth-code-length u32)

;; Primary storage for event information and metadata
(define-map events-database
  { event-id: uint }
  {
    organizer: principal,
    title: (string-ascii 100),
    description: (string-utf8 500),
    venue: (string-ascii 100),
    event-date: uint,
    price-per-ticket: uint,
    total-capacity: uint,
    tickets-sold: uint,
    is-active: bool,
    allows-resale: bool,
    max-resale-price: uint
  }
)

;; Individual ticket records with ownership and status tracking
(define-map tickets-database
  { event-id: uint, ticket-id: uint }
  {
    owner: principal,
    current-resale-price: uint,
    is-listed-for-resale: bool,
    is-used: bool,
    is-checked-in: bool
  }
)

;; Track total events created per organizer
(define-map organizer-event-count
  { organizer: principal }
  { events-created: uint }
)

;; User ticket collections for efficient ownership queries
(define-map user-ticket-collections
  { owner: principal, event-id: uint }
  { ticket-ids: (list 100 uint) }
)

;; Cryptographic authentication codes for ticket validation
(define-map ticket-auth-codes
  { event-id: uint, ticket-id: uint }
  { auth-code: (buff 32) }
)

;; Input validation functions
(define-private (is-valid-title (title (string-ascii 100)))
  (and (> (len title) u0) (<= (len title) u100))
)

(define-private (is-valid-description (description (string-utf8 500)))
  (and (> (len description) u0) (<= (len description) u500))
)

(define-private (is-valid-venue (venue (string-ascii 100)))
  (and (> (len venue) u0) (<= (len venue) u100))
)

(define-private (is-valid-price (price uint))
  (and (> price u0) (<= price max-ticket-price))
)

(define-private (is-valid-resale-price (price uint))
  (<= price max-ticket-price)
)

;; Get organizer's total event count
(define-read-only (get-organizer-event-count (organizer principal))
  (default-to u0 (get events-created (map-get? organizer-event-count { organizer: organizer })))
)

;; Increment and return new event count for organizer
(define-private (increment-event-count (organizer principal))
  (let ((current-count (get-organizer-event-count organizer)))
    (map-set organizer-event-count
      { organizer: organizer }
      { events-created: (+ current-count u1) }
    )
    (+ current-count u1)
  )
)

;; Get user's tickets for a specific event
(define-read-only (get-user-tickets (owner principal) (event-id uint))
  (default-to (list) 
    (get ticket-ids (map-get? user-ticket-collections { owner: owner, event-id: event-id }))
  )
)

;; Add ticket to user's collection
(define-private (add-ticket-to-collection (owner principal) (event-id uint) (ticket-id uint))
  (let ((current-tickets (get-user-tickets owner event-id)))
    (map-set user-ticket-collections
      { owner: owner, event-id: event-id }
      { ticket-ids: (unwrap-panic (as-max-len? (append current-tickets ticket-id) u100)) }
    )
    true
  )
)

;; Remove ticket from user's collection
(define-private (remove-ticket-from-collection (owner principal) (event-id uint) (ticket-id uint))
  (let ((current-tickets (get-user-tickets owner event-id)))
    (map-set user-ticket-collections
      { owner: owner, event-id: event-id }
      { ticket-ids: (list) }
    )
    true
  )
)

;; Generate cryptographic authentication code for ticket validation
(define-private (generate-auth-code (event-id uint) (ticket-id uint) (seed uint))
  (sha256 (concat (concat 
    (unwrap-panic (to-consensus-buff? event-id))
    (unwrap-panic (to-consensus-buff? ticket-id)))
    (unwrap-panic (to-consensus-buff? seed)))
  )
)

;; Validation helper functions
(define-private (event-exists (event-id uint))
  (is-some (map-get? events-database { event-id: event-id }))
)

(define-private (ticket-exists (event-id uint) (ticket-id uint))
  (is-some (map-get? tickets-database { event-id: event-id, ticket-id: ticket-id }))
)

(define-private (is-event-organizer (event-id uint) (user principal))
  (match (map-get? events-database { event-id: event-id })
    event-info (is-eq (get organizer event-info) user)
    false
  )
)

(define-private (is-ticket-owner (event-id uint) (ticket-id uint) (user principal))
  (match (map-get? tickets-database { event-id: event-id, ticket-id: ticket-id })
    ticket-info (is-eq (get owner ticket-info) user)
    false
  )
)

(define-private (is-event-active (event-id uint))
  (match (map-get? events-database { event-id: event-id })
    event-info (get is-active event-info)
    false
  )
)

(define-private (is-event-upcoming (event-id uint))
  (match (map-get? events-database { event-id: event-id })
    event-info (< block-height (get event-date event-info))
    false
  )
)

(define-private (is-ticket-unused (event-id uint) (ticket-id uint))
  (match (map-get? tickets-database { event-id: event-id, ticket-id: ticket-id })
    ticket-info (not (get is-used ticket-info))
    false
  )
)

(define-private (is-not-checked-in (event-id uint) (ticket-id uint))
  (match (map-get? tickets-database { event-id: event-id, ticket-id: ticket-id })
    ticket-info (not (get is-checked-in ticket-info))
    false
  )
)

;; Create a new event with comprehensive validation
(define-public (create-event 
  (title (string-ascii 100))
  (description (string-utf8 500))
  (venue (string-ascii 100))
  (event-date uint)
  (price-per-ticket uint)
  (total-capacity uint)
  (allows-resale bool)
  (max-resale-price uint)
)
  (let 
    (
      (organizer tx-sender)
      (validated-title (begin (asserts! (is-valid-title title) ERR-INVALID-INPUT) title))
      (validated-description (begin (asserts! (is-valid-description description) ERR-INVALID-INPUT) description))
      (validated-venue (begin (asserts! (is-valid-venue venue) ERR-INVALID-INPUT) venue))
      (validated-price (begin (asserts! (is-valid-price price-per-ticket) ERR-INVALID-PRICE-RANGE) price-per-ticket))
      (validated-max-resale (begin (asserts! (is-valid-resale-price max-resale-price) ERR-INVALID-INPUT) max-resale-price))
      (new-event-id (increment-event-count organizer))
    )
    
    (asserts! (> event-date block-height) ERR-INVALID-DATE)
    (asserts! (> total-capacity u0) ERR-INVALID-QUANTITY)
    
    (map-set events-database
      { event-id: new-event-id }
      {
        organizer: organizer,
        title: validated-title,
        description: validated-description,
        venue: validated-venue,
        event-date: event-date,
        price-per-ticket: validated-price,
        total-capacity: total-capacity,
        tickets-sold: u0,
        is-active: true,
        allows-resale: allows-resale,
        max-resale-price: validated-max-resale
      }
    )
    
    (ok new-event-id)
  )
)

;; Update existing event details (organizer only)
(define-public (update-event
  (event-id uint)
  (title (string-ascii 100))
  (description (string-utf8 500))
  (venue (string-ascii 100))
  (event-date uint)
  (is-active bool)
  (allows-resale bool)
  (max-resale-price uint)
)
  (let 
    (
      (organizer tx-sender)
      (validated-title (begin (asserts! (is-valid-title title) ERR-INVALID-INPUT) title))
      (validated-description (begin (asserts! (is-valid-description description) ERR-INVALID-INPUT) description))
      (validated-venue (begin (asserts! (is-valid-venue venue) ERR-INVALID-INPUT) venue))
      (validated-max-resale (begin (asserts! (is-valid-resale-price max-resale-price) ERR-INVALID-INPUT) max-resale-price))
    )
    
    (asserts! (event-exists event-id) ERR-EVENT-NOT-FOUND)
    (asserts! (is-event-organizer event-id organizer) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (> event-date block-height) ERR-INVALID-DATE)
    
    (match (map-get? events-database { event-id: event-id })
      current-event 
      (begin
        (map-set events-database
          { event-id: event-id }
          {
            organizer: organizer,
            title: validated-title,
            description: validated-description,
            venue: validated-venue,
            event-date: event-date,
            price-per-ticket: (get price-per-ticket current-event),
            total-capacity: (get total-capacity current-event),
            tickets-sold: (get tickets-sold current-event),
            is-active: is-active,
            allows-resale: allows-resale,
            max-resale-price: validated-max-resale
          }
        )
        (ok true)
      )
      ERR-EVENT-NOT-FOUND
    )
  )
)

;; Deactivate event (organizer only)
(define-public (deactivate-event (event-id uint))
  (let
    (
      (organizer tx-sender)
      (event-info (unwrap! (map-get? events-database { event-id: event-id }) ERR-EVENT-NOT-FOUND))
    )
    
    (asserts! (is-event-organizer event-id organizer) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-event-upcoming event-id) ERR-EVENT-EXPIRED)
    
    (map-set events-database
      { event-id: event-id }
      (merge event-info { is-active: false })
    )
    
    (ok true)
  )
)

;; Purchase a single ticket with payment processing
(define-public (buy-ticket (event-id uint))
  (let 
    (
      (buyer tx-sender)
      (event-info (unwrap! (map-get? events-database { event-id: event-id }) ERR-EVENT-NOT-FOUND))
      (ticket-price (get price-per-ticket event-info))
      (capacity (get total-capacity event-info))
      (sold-count (get tickets-sold event-info))
      (organizer (get organizer event-info))
      (new-ticket-id (+ sold-count u1))
    )
    
    (asserts! (is-event-active event-id) ERR-EVENT-NOT-FOUND)
    (asserts! (is-event-upcoming event-id) ERR-EVENT-EXPIRED)
    (asserts! (<= new-ticket-id capacity) ERR-TICKETS-SOLD-OUT)
    
    ;; Process payment from buyer to organizer
    (try! (stx-transfer? ticket-price buyer organizer))
    
    ;; Update event ticket sales count
    (map-set events-database
      { event-id: event-id }
      (merge event-info { tickets-sold: new-ticket-id })
    )
    
    (let
      (
        (auth-code (generate-auth-code event-id new-ticket-id block-height))
      )
      
      ;; Create ticket record
      (map-set tickets-database
        { event-id: event-id, ticket-id: new-ticket-id }
        {
          owner: buyer,
          current-resale-price: u0,
          is-listed-for-resale: false,
          is-used: false,
          is-checked-in: false
        }
      )
      
      ;; Store authentication code
      (map-set ticket-auth-codes
        { event-id: event-id, ticket-id: new-ticket-id }
        { auth-code: auth-code }
      )
      
      ;; Add to user's ticket collection
      (add-ticket-to-collection buyer event-id new-ticket-id)
      
      (ok new-ticket-id)
    )
  )
)

;; Purchase two tickets in one transaction
(define-public (buy-multiple-tickets (event-id uint))
  (let
    (
      (ticket-one (try! (buy-ticket event-id)))
      (ticket-two (try! (buy-ticket event-id)))
    )
    (ok (list ticket-one ticket-two))
  )
)

;; Purchase five tickets for group events
(define-public (buy-group-tickets (event-id uint))
  (let
    (
      (ticket-1 (try! (buy-ticket event-id)))
      (ticket-2 (try! (buy-ticket event-id)))
      (ticket-3 (try! (buy-ticket event-id)))
      (ticket-4 (try! (buy-ticket event-id)))
      (ticket-5 (try! (buy-ticket event-id)))
    )
    (ok (list ticket-1 ticket-2 ticket-3 ticket-4 ticket-5))
  )
)

;; List ticket on secondary marketplace
(define-public (list-for-resale (event-id uint) (ticket-id uint) (resale-price uint))
  (let
    (
      (seller tx-sender)
      (event-info (unwrap! (map-get? events-database { event-id: event-id }) ERR-EVENT-NOT-FOUND))
      (price-limit (get max-resale-price event-info))
      (validated-price (begin (asserts! (is-valid-price resale-price) ERR-INVALID-PRICE-RANGE) resale-price))
    )
    
    (asserts! (ticket-exists event-id ticket-id) ERR-TICKET-NOT-FOUND)
    (asserts! (is-ticket-owner event-id ticket-id seller) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (get allows-resale event-info) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-event-upcoming event-id) ERR-EVENT-EXPIRED)
    (asserts! (is-ticket-unused event-id ticket-id) ERR-TICKET-ALREADY-USED)
    (asserts! (is-not-checked-in event-id ticket-id) ERR-ALREADY-CHECKED-IN)
    (asserts! (<= validated-price price-limit) ERR-INVALID-PRICE-RANGE)
    
    (match (map-get? tickets-database { event-id: event-id, ticket-id: ticket-id })
      ticket-info
      (begin
        (map-set tickets-database
          { event-id: event-id, ticket-id: ticket-id }
          (merge ticket-info { current-resale-price: validated-price, is-listed-for-resale: true })
        )
        (ok true)
      )
      ERR-TICKET-NOT-FOUND
    )
  )
)

;; Remove ticket from resale marketplace
(define-public (remove-from-resale (event-id uint) (ticket-id uint))
  (let ((owner tx-sender))
    
    (asserts! (ticket-exists event-id ticket-id) ERR-TICKET-NOT-FOUND)
    (asserts! (is-ticket-owner event-id ticket-id owner) ERR-UNAUTHORIZED-ACCESS)
    
    (match (map-get? tickets-database { event-id: event-id, ticket-id: ticket-id })
      ticket-info
      (begin
        (map-set tickets-database
          { event-id: event-id, ticket-id: ticket-id }
          (merge ticket-info { is-listed-for-resale: false })
        )
        (ok true)
      )
      ERR-TICKET-NOT-FOUND
    )
  )
)

;; Purchase ticket from secondary marketplace
(define-public (buy-resale-ticket (event-id uint) (ticket-id uint))
  (let
    (
      (buyer tx-sender)
      (ticket-info (unwrap! (map-get? tickets-database { event-id: event-id, ticket-id: ticket-id }) ERR-TICKET-NOT-FOUND))
      (current-owner (get owner ticket-info))
      (resale-price (get current-resale-price ticket-info))
      (is-for-sale (get is-listed-for-resale ticket-info))
      (event-info (unwrap! (map-get? events-database { event-id: event-id }) ERR-EVENT-NOT-FOUND))
    )
    
    (asserts! (is-event-active event-id) ERR-EVENT-NOT-FOUND)
    (asserts! (is-event-upcoming event-id) ERR-EVENT-EXPIRED)
    (asserts! is-for-sale ERR-NOT-AVAILABLE-FOR-SALE)
    (asserts! (is-ticket-unused event-id ticket-id) ERR-TICKET-ALREADY-USED)
    (asserts! (is-not-checked-in event-id ticket-id) ERR-ALREADY-CHECKED-IN)
    (asserts! (not (is-eq buyer current-owner)) ERR-SELF-TRANSFER-PROHIBITED)
    
    ;; Process resale payment
    (try! (stx-transfer? resale-price buyer current-owner))
    
    ;; Transfer ownership
    (remove-ticket-from-collection current-owner event-id ticket-id)
    (add-ticket-to-collection buyer event-id ticket-id)
    
    (map-set tickets-database
      { event-id: event-id, ticket-id: ticket-id }
      {
        owner: buyer,
        current-resale-price: u0,
        is-listed-for-resale: false,
        is-used: false,
        is-checked-in: false
      }
    )
    
    (ok true)
  )
)

;; Transfer ticket ownership as gift
(define-public (transfer-ticket (event-id uint) (ticket-id uint) (recipient principal))
  (let
    (
      (current-owner tx-sender)
      (ticket-info (unwrap! (map-get? tickets-database { event-id: event-id, ticket-id: ticket-id }) ERR-TICKET-NOT-FOUND))
    )
    
    (asserts! (is-ticket-owner event-id ticket-id current-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-ticket-unused event-id ticket-id) ERR-TICKET-ALREADY-USED)
    (asserts! (is-not-checked-in event-id ticket-id) ERR-ALREADY-CHECKED-IN)
    (asserts! (not (is-eq current-owner recipient)) ERR-SELF-TRANSFER-PROHIBITED)
    
    ;; Transfer ownership
    (remove-ticket-from-collection current-owner event-id ticket-id)
    (add-ticket-to-collection recipient event-id ticket-id)
    
    (map-set tickets-database
      { event-id: event-id, ticket-id: ticket-id }
      (merge ticket-info { owner: recipient, is-listed-for-resale: false, current-resale-price: u0 })
    )
    
    (ok true)
  )
)

;; Validate ticket with cryptographic authentication (organizer only)
(define-public (validate-ticket (event-id uint) (ticket-id uint) (auth-code (buff 32)))
  (let
    (
      (organizer tx-sender)
      (event-info (unwrap! (map-get? events-database { event-id: event-id }) ERR-EVENT-NOT-FOUND))
      (ticket-info (unwrap! (map-get? tickets-database { event-id: event-id, ticket-id: ticket-id }) ERR-TICKET-NOT-FOUND))
      (stored-auth (unwrap! (map-get? ticket-auth-codes { event-id: event-id, ticket-id: ticket-id }) ERR-TICKET-NOT-FOUND))
    )
    
    (asserts! (is-event-organizer event-id organizer) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-ticket-unused event-id ticket-id) ERR-TICKET-ALREADY-USED)
    
    ;; Verify authentication code
    (asserts! (is-eq auth-code (get auth-code stored-auth)) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Mark ticket as used
    (map-set tickets-database
      { event-id: event-id, ticket-id: ticket-id }
      (merge ticket-info { is-used: true })
    )
    
    (ok true)
  )
)

;; Check in attendee at event (organizer only)
(define-public (check-in-attendee (event-id uint) (ticket-id uint))
  (let
    (
      (organizer tx-sender)
      (event-info (unwrap! (map-get? events-database { event-id: event-id }) ERR-EVENT-NOT-FOUND))
      (ticket-info (unwrap! (map-get? tickets-database { event-id: event-id, ticket-id: ticket-id }) ERR-TICKET-NOT-FOUND))
    )
    
    (asserts! (is-event-organizer event-id organizer) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-not-checked-in event-id ticket-id) ERR-ALREADY-CHECKED-IN)
    
    ;; Mark attendee as checked in
    (map-set tickets-database
      { event-id: event-id, ticket-id: ticket-id }
      (merge ticket-info { is-checked-in: true })
    )
    
    (ok true)
  )
)

;; Read-only functions for querying data

;; Get complete event information
(define-read-only (get-event-details (event-id uint))
  (match (map-get? events-database { event-id: event-id })
    event-info (ok event-info)
    ERR-EVENT-NOT-FOUND
  )
)

;; Get complete ticket information
(define-read-only (get-ticket-details (event-id uint) (ticket-id uint))
  (match (map-get? tickets-database { event-id: event-id, ticket-id: ticket-id })
    ticket-info (ok ticket-info)
    ERR-TICKET-NOT-FOUND
  )
)

;; Get user's tickets for specific event
(define-read-only (get-user-event-tickets (owner principal) (event-id uint))
  (ok (get-user-tickets owner event-id))
)

;; Verify ticket ownership and validity
(define-read-only (verify-ownership (event-id uint) (ticket-id uint) (claimed-owner principal))
  (match (map-get? tickets-database { event-id: event-id, ticket-id: ticket-id })
    ticket-info (ok (and 
      (is-eq (get owner ticket-info) claimed-owner)
      (is-ticket-unused event-id ticket-id)
      (is-not-checked-in event-id ticket-id)
    ))
    ERR-TICKET-NOT-FOUND
  )
)

;; Get organizer's total events created
(define-read-only (get-total-events-created (organizer principal))
  (match (map-get? organizer-event-count { organizer: organizer })
    count-info (ok (get events-created count-info))
    (ok u0)
  )
)

;; Verify ticket authentication code
(define-read-only (verify-auth-code (event-id uint) (ticket-id uint) (submitted-code (buff 32)))
  (match (map-get? ticket-auth-codes { event-id: event-id, ticket-id: ticket-id })
    auth-info (ok (is-eq (get auth-code auth-info) submitted-code))
    (ok false)
  )
)

;; Get remaining ticket availability for event
(define-read-only (get-available-tickets (event-id uint))
  (match (map-get? events-database { event-id: event-id })
    event-info (ok (- (get total-capacity event-info) (get tickets-sold event-info)))
    (ok u0)
  )
)

;; Get user's complete ticket portfolio (placeholder)
(define-read-only (get-user-portfolio (owner principal))
  (ok (list))
)