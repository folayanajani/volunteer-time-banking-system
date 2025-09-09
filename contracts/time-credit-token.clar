;; Title: Time Credit Token Contract
;; Description: A time-based token system for rewarding volunteer work
;; Written by: Volunteer Time Banking System
;; Deployed by: Community Organization

;; Constants for error handling
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_INSUFFICIENT_BALANCE (err u402))
(define-constant ERR_INVALID_AMOUNT (err u403))
(define-constant ERR_USER_NOT_FOUND (err u404))
(define-constant ERR_ALREADY_EXISTS (err u405))
(define-constant ERR_TRANSFER_FAILED (err u406))
(define-constant ERR_MINT_FAILED (err u407))
(define-constant ERR_BURN_FAILED (err u408))
(define-constant ERR_INVALID_PRINCIPAL (err u409))
(define-constant ERR_CONTRACT_PAUSED (err u410))

;; Token configuration constants
(define-constant TOKEN_NAME "VolunteerTimeCredit")
(define-constant TOKEN_SYMBOL "VTC")
(define-constant TOKEN_DECIMALS u0)
(define-constant MAX_SUPPLY u1000000000) ;; 1 billion time credits max
(define-constant MIN_TRANSFER_AMOUNT u1)
(define-constant CREDITS_PER_HOUR u60) ;; 60 credits per hour (1 credit per minute)

;; Contract owner and admin management
(define-data-var contract-owner principal tx-sender)
(define-data-var contract-paused bool false)
(define-data-var total-supply uint u0)
(define-data-var next-user-id uint u1)

;; Data structures
(define-map balances principal uint)
(define-map user-profiles 
  principal 
  {
    user-id: uint,
    name: (string-ascii 100),
    joined-at: uint,
    total-earned: uint,
    total-spent: uint,
    is-verified: bool
  }
)

;; Transaction history tracking
(define-map transaction-history 
  uint 
  {
    from: principal,
    to: principal,
    amount: uint,
    transaction-type: (string-ascii 20),
    timestamp: uint,
    description: (string-ascii 200)
  }
)

(define-data-var next-transaction-id uint u1)

;; Authorized minters (organizations that can issue credits)
(define-map authorized-minters principal bool)

;; Credit freezing for disputed transactions
(define-map frozen-credits principal uint)

;; Read-only functions
(define-read-only (get-name)
  (ok TOKEN_NAME)
)

(define-read-only (get-symbol)
  (ok TOKEN_SYMBOL)
)

(define-read-only (get-decimals)
  (ok TOKEN_DECIMALS)
)

(define-read-only (get-total-supply)
  (ok (var-get total-supply))
)

(define-read-only (get-balance (account principal))
  (ok (default-to u0 (map-get? balances account)))
)

(define-read-only (get-user-profile (user principal))
  (ok (map-get? user-profiles user))
)

(define-read-only (get-transaction (tx-id uint))
  (ok (map-get? transaction-history tx-id))
)

(define-read-only (is-authorized-minter (minter principal))
  (default-to false (map-get? authorized-minters minter))
)

(define-read-only (get-frozen-credits (account principal))
  (default-to u0 (map-get? frozen-credits account))
)

(define-read-only (get-available-balance (account principal))
  (let (
    (total-balance (default-to u0 (map-get? balances account)))
    (frozen-amount (get-frozen-credits account))
  )
    (ok (if (>= total-balance frozen-amount)
        (- total-balance frozen-amount)
        u0
    ))
  )
)

(define-read-only (get-contract-info)
  (ok {
    name: TOKEN_NAME,
    symbol: TOKEN_SYMBOL,
    decimals: TOKEN_DECIMALS,
    total-supply: (var-get total-supply),
    max-supply: MAX_SUPPLY,
    credits-per-hour: CREDITS_PER_HOUR,
    is-paused: (var-get contract-paused),
    owner: (var-get contract-owner)
  })
)

;; Private helper functions
(define-private (is-valid-amount (amount uint))
  (and (>= amount MIN_TRANSFER_AMOUNT) (<= amount MAX_SUPPLY))
)

(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-contract-active)
  (not (var-get contract-paused))
)

(define-private (record-transaction (from principal) (to principal) (amount uint) (tx-type (string-ascii 20)) (description (string-ascii 200)))
  (let (
    (tx-id (var-get next-transaction-id))
  )
    (map-set transaction-history tx-id {
      from: from,
      to: to,
      amount: amount,
      transaction-type: tx-type,
      timestamp: block-height,
      description: description
    })
    (var-set next-transaction-id (+ tx-id u1))
    (ok tx-id)
  )
)

;; Public functions
(define-public (register-user (name (string-ascii 100)))
  (let (
    (user-id (var-get next-user-id))
  )
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-none (map-get? user-profiles tx-sender)) ERR_ALREADY_EXISTS)
    (asserts! (> (len name) u0) ERR_INVALID_AMOUNT)
    
    (map-set user-profiles tx-sender {
      user-id: user-id,
      name: name,
      joined-at: block-height,
      total-earned: u0,
      total-spent: u0,
      is-verified: false
    })
    
    (var-set next-user-id (+ user-id u1))
    (ok user-id)
  )
)

(define-public (mint-credits (recipient principal) (amount uint) (description (string-ascii 200)))
  (begin
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-authorized-minter tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-amount amount) ERR_INVALID_AMOUNT)
    (asserts! (<= (+ (var-get total-supply) amount) MAX_SUPPLY) ERR_INVALID_AMOUNT)
    (asserts! (is-some (map-get? user-profiles recipient)) ERR_USER_NOT_FOUND)
    
    (let (
      (current-balance (default-to u0 (map-get? balances recipient)))
      (new-balance (+ current-balance amount))
      (user-profile (unwrap! (map-get? user-profiles recipient) ERR_USER_NOT_FOUND))
    )
      ;; Update recipient balance
      (map-set balances recipient new-balance)
      
      ;; Update total supply
      (var-set total-supply (+ (var-get total-supply) amount))
      
      ;; Update user profile
      (map-set user-profiles recipient 
        (merge user-profile { total-earned: (+ (get total-earned user-profile) amount) })
      )
      
      ;; Record transaction
      (unwrap! (record-transaction tx-sender recipient amount "mint" description) ERR_MINT_FAILED)
      
      (ok new-balance)
    )
  )
)

(define-public (transfer-credits (recipient principal) (amount uint) (description (string-ascii 200)))
  (begin
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-valid-amount amount) ERR_INVALID_AMOUNT)
    (asserts! (not (is-eq tx-sender recipient)) ERR_INVALID_PRINCIPAL)
    (asserts! (is-some (map-get? user-profiles recipient)) ERR_USER_NOT_FOUND)
    
    (let (
      (sender-balance (default-to u0 (map-get? balances tx-sender)))
      (sender-available (unwrap! (get-available-balance tx-sender) ERR_TRANSFER_FAILED))
      (recipient-balance (default-to u0 (map-get? balances recipient)))
      (sender-profile (unwrap! (map-get? user-profiles tx-sender) ERR_USER_NOT_FOUND))
    )
      (asserts! (>= sender-available amount) ERR_INSUFFICIENT_BALANCE)
      
      ;; Update balances
      (map-set balances tx-sender (- sender-balance amount))
      (map-set balances recipient (+ recipient-balance amount))
      
      ;; Update sender profile
      (map-set user-profiles tx-sender
        (merge sender-profile { total-spent: (+ (get total-spent sender-profile) amount) })
      )
      
      ;; Record transaction
      (unwrap! (record-transaction tx-sender recipient amount "transfer" description) ERR_TRANSFER_FAILED)
      
      (ok amount)
    )
  )
)

(define-public (burn-credits (amount uint) (description (string-ascii 200)))
  (begin
    (asserts! (is-contract-active) ERR_CONTRACT_PAUSED)
    (asserts! (is-valid-amount amount) ERR_INVALID_AMOUNT)
    
    (let (
      (current-balance (default-to u0 (map-get? balances tx-sender)))
      (available-balance (unwrap! (get-available-balance tx-sender) ERR_BURN_FAILED))
      (user-profile (unwrap! (map-get? user-profiles tx-sender) ERR_USER_NOT_FOUND))
    )
      (asserts! (>= available-balance amount) ERR_INSUFFICIENT_BALANCE)
      
      ;; Update balance
      (map-set balances tx-sender (- current-balance amount))
      
      ;; Update total supply
      (var-set total-supply (- (var-get total-supply) amount))
      
      ;; Update user profile
      (map-set user-profiles tx-sender
        (merge user-profile { total-spent: (+ (get total-spent user-profile) amount) })
      )
      
      ;; Record transaction
      (unwrap! (record-transaction tx-sender tx-sender amount "burn" description) ERR_BURN_FAILED)
      
      (ok (- current-balance amount))
    )
  )
)

;; Administrative functions
(define-public (add-authorized-minter (minter principal))
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (map-set authorized-minters minter true)
    (ok true)
  )
)

(define-public (remove-authorized-minter (minter principal))
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (map-set authorized-minters minter false)
    (ok true)
  )
)

(define-public (verify-user (user principal))
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (let (
      (user-profile (unwrap! (map-get? user-profiles user) ERR_USER_NOT_FOUND))
    )
      (map-set user-profiles user (merge user-profile { is-verified: true }))
      (ok true)
    )
  )
)

(define-public (freeze-credits (account principal) (amount uint))
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (let (
      (current-balance (default-to u0 (map-get? balances account)))
      (current-frozen (get-frozen-credits account))
    )
      (asserts! (<= (+ current-frozen amount) current-balance) ERR_INSUFFICIENT_BALANCE)
      (map-set frozen-credits account (+ current-frozen amount))
      (ok true)
    )
  )
)

(define-public (unfreeze-credits (account principal) (amount uint))
  (begin
    (asserts! (is-contract-owner) ERR_NOT_AUTHORIZED)
    (let (
      (current-frozen (get-frozen-credits account))
    )
      (asserts! (>= current-frozen amount) ERR_INSUFFICIENT_BALANCE)
      (map-set frozen-credits account (- current-frozen amount))
      (ok true)
    )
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

;; Initialize contract by adding deployer as authorized minter
(begin
  (map-set authorized-minters tx-sender true)
)
