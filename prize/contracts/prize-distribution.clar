;; Randomized Prize Distribution Contract
;; A secure contract for managing prize pools and random distributions

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_FUNDS (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_NO_ACTIVE_POOL (err u103))
(define-constant ERR_ALREADY_PARTICIPATED (err u104))
(define-constant ERR_POOL_NOT_READY (err u105))
(define-constant ERR_INVALID_POOL (err u106))
(define-constant ERR_NO_PARTICIPANTS (err u107))
(define-constant MIN_ENTRY_FEE u1000000) ;; 1 STX in microSTX

;; Data Variables
(define-data-var next-pool-id uint u1)
(define-data-var contract-fee-rate uint u5) ;; 5% fee
(define-data-var nonce uint u0)

;; Data Maps
(define-map prize-pools uint {
    creator: principal,
    total-pool: uint,
    entry-fee: uint,
    max-participants: uint,
    current-participants: uint,
    is-active: bool,
    winner: (optional principal),
    end-block: uint,
    created-block: uint
})

(define-map participants {pool-id: uint, participant-index: uint} principal)
(define-map user-participation {pool-id: uint, user: principal} uint)
(define-map user-pools principal (list 50 uint))

;; Read-only functions
(define-read-only (get-pool-info (pool-id uint))
    (map-get? prize-pools pool-id)
)

(define-read-only (get-participant-by-index (pool-id uint) (index uint))
    (map-get? participants {pool-id: pool-id, participant-index: index})
)

(define-read-only (is-user-participating (pool-id uint) (user principal))
    (is-some (map-get? user-participation {pool-id: pool-id, user: user}))
)

(define-read-only (get-user-pools (user principal))
    (default-to (list) (map-get? user-pools user))
)

(define-read-only (get-contract-balance)
    (stx-get-balance (as-contract tx-sender))
)

(define-read-only (calculate-winner-prize (pool-id uint))
    (match (map-get? prize-pools pool-id)
        pool-data (let ((total (get total-pool pool-data))
                       (fee (/ (* total (var-get contract-fee-rate)) u100)))
                   (ok (- total fee)))
        (err ERR_INVALID_POOL)
    )
)

(define-read-only (get-pool-status (pool-id uint))
    (match (map-get? prize-pools pool-id)
        pool-data (ok {
            is-active: (get is-active pool-data),
            is-full: (>= (get current-participants pool-data) (get max-participants pool-data)),
            is-expired: (>= block-height (get end-block pool-data)),
            can-draw: (and 
                (get is-active pool-data)
                (>= block-height (get end-block pool-data))
                (> (get current-participants pool-data) u0)
                (is-none (get winner pool-data))
            )
        })
        (err ERR_INVALID_POOL)
    )
)

(define-read-only (get-next-pool-id)
    (var-get next-pool-id)
)

(define-read-only (get-fee-rate)
    (var-get contract-fee-rate)
)

;; Private functions
(define-private (generate-random-index (pool-id uint) (participant-count uint))
    (let ((current-nonce (var-get nonce))
          (block-info (unwrap-panic (get-block-info? time (- block-height u1))))
          (random-seed (+ (+ pool-id block-height) (+ current-nonce block-info))))
        (var-set nonce (+ current-nonce u1))
        (mod random-seed participant-count)
    )
)

(define-private (update-user-pools (user principal) (pool-id uint))
    (let ((current-pools (get-user-pools user)))
        (map-set user-pools user (unwrap-panic (as-max-len? (append current-pools pool-id) u50)))
    )
)

;; Public functions
(define-public (create-prize-pool (entry-fee uint) (max-participants uint) (duration-blocks uint))
    (let ((pool-id (var-get next-pool-id))
          (end-block (+ block-height duration-blocks)))
        (asserts! (>= entry-fee MIN_ENTRY_FEE) ERR_INVALID_AMOUNT)
        (asserts! (and (> max-participants u1) (<= max-participants u100)) ERR_INVALID_AMOUNT)
        (asserts! (and (> duration-blocks u0) (<= duration-blocks u52560)) ERR_INVALID_AMOUNT) ;; Max ~1 year
        
        (map-set prize-pools pool-id {
            creator: tx-sender,
            total-pool: u0,
            entry-fee: entry-fee,
            max-participants: max-participants,
            current-participants: u0,
            is-active: true,
            winner: none,
            end-block: end-block,
            created-block: block-height
        })
        
        (var-set next-pool-id (+ pool-id u1))
        (update-user-pools tx-sender pool-id)
        (ok pool-id)
    )
)

(define-public (join-pool (pool-id uint))
    (let ((pool-data (unwrap! (map-get? prize-pools pool-id) ERR_INVALID_POOL))
          (participant-index (get current-participants pool-data)))
        (asserts! (get is-active pool-data) ERR_NO_ACTIVE_POOL)
        (asserts! (< block-height (get end-block pool-data)) ERR_POOL_NOT_READY)
        (asserts! (< participant-index (get max-participants pool-data)) ERR_POOL_NOT_READY)
        (asserts! (not (is-user-participating pool-id tx-sender)) ERR_ALREADY_PARTICIPATED)
        (asserts! (>= (stx-get-balance tx-sender) (get entry-fee pool-data)) ERR_INSUFFICIENT_FUNDS)
        
        (try! (stx-transfer? (get entry-fee pool-data) tx-sender (as-contract tx-sender)))
        
        (map-set participants {pool-id: pool-id, participant-index: participant-index} tx-sender)
        (map-set user-participation {pool-id: pool-id, user: tx-sender} participant-index)
        
        (map-set prize-pools pool-id (merge pool-data {
            current-participants: (+ participant-index u1),
            total-pool: (+ (get total-pool pool-data) (get entry-fee pool-data))
        }))
        
        (update-user-pools tx-sender pool-id)
        (ok participant-index)
    )
)

(define-public (draw-winner (pool-id uint))
    (let ((pool-data (unwrap! (map-get? prize-pools pool-id) ERR_INVALID_POOL)))
        (asserts! (get is-active pool-data) ERR_NO_ACTIVE_POOL)
        (asserts! (>= block-height (get end-block pool-data)) ERR_POOL_NOT_READY)
        (asserts! (> (get current-participants pool-data) u0) ERR_NO_PARTICIPANTS)
        (asserts! (is-none (get winner pool-data)) ERR_POOL_NOT_READY)
        
        (let ((winner-index (generate-random-index pool-id (get current-participants pool-data)))
              (winner-principal (unwrap! (get-participant-by-index pool-id winner-index) ERR_NO_PARTICIPANTS))
              (prize-amount (unwrap! (calculate-winner-prize pool-id) ERR_INVALID_POOL))
              (fee-amount (- (get total-pool pool-data) prize-amount)))
            
            (try! (as-contract (stx-transfer? prize-amount tx-sender winner-principal)))
            (if (> fee-amount u0)
                (try! (as-contract (stx-transfer? fee-amount tx-sender CONTRACT_OWNER)))
                true
            )
            
            (map-set prize-pools pool-id (merge pool-data {
                is-active: false,
                winner: (some winner-principal)
            }))
            
            (ok {winner: winner-principal, prize: prize-amount, index: winner-index})
        )
    )
)

(define-public (auto-draw-if-full (pool-id uint))
    (let ((pool-data (unwrap! (map-get? prize-pools pool-id) ERR_INVALID_POOL)))
        (asserts! (get is-active pool-data) ERR_NO_ACTIVE_POOL)
        (asserts! (>= (get current-participants pool-data) (get max-participants pool-data)) ERR_POOL_NOT_READY)
        (asserts! (is-none (get winner pool-data)) ERR_POOL_NOT_READY)
        
        (let ((winner-index (generate-random-index pool-id (get current-participants pool-data)))
              (winner-principal (unwrap! (get-participant-by-index pool-id winner-index) ERR_NO_PARTICIPANTS))
              (prize-amount (unwrap! (calculate-winner-prize pool-id) ERR_INVALID_POOL))
              (fee-amount (- (get total-pool pool-data) prize-amount)))
            
            (try! (as-contract (stx-transfer? prize-amount tx-sender winner-principal)))
            (if (> fee-amount u0)
                (try! (as-contract (stx-transfer? fee-amount tx-sender CONTRACT_OWNER)))
                true
            )
            
            (map-set prize-pools pool-id (merge pool-data {
                is-active: false,
                winner: (some winner-principal)
            }))
            
            (ok {winner: winner-principal, prize: prize-amount, index: winner-index})
        )
    )
)

(define-public (emergency-close-pool (pool-id uint))
    (let ((pool-data (unwrap! (map-get? prize-pools pool-id) ERR_INVALID_POOL)))
        (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-eq tx-sender (get creator pool-data))) ERR_UNAUTHORIZED)
        (asserts! (get is-active pool-data) ERR_NO_ACTIVE_POOL)
        
        (map-set prize-pools pool-id (merge pool-data {is-active: false}))
        (ok true)
    )
)

(define-public (update-fee-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (<= new-rate u10) ERR_INVALID_AMOUNT) ;; Max 10% fee
        (var-set contract-fee-rate new-rate)
        (ok true)
    )
)

(define-public (withdraw-fees)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (let ((balance (stx-get-balance (as-contract tx-sender))))
            (asserts! (> balance u0) ERR_INSUFFICIENT_FUNDS)
            (try! (as-contract (stx-transfer? balance tx-sender CONTRACT_OWNER)))
            (ok balance)
        )
    )
)

(define-public (get-pool-participants-count (pool-id uint))
    (match (map-get? prize-pools pool-id)
        pool-data (ok (get current-participants pool-data))
        (err ERR_INVALID_POOL)
    )
)

(define-public (force-draw-winner (pool-id uint))
    (let ((pool-data (unwrap! (map-get? prize-pools pool-id) ERR_INVALID_POOL)))
        (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-eq tx-sender (get creator pool-data))) ERR_UNAUTHORIZED)
        (asserts! (get is-active pool-data) ERR_NO_ACTIVE_POOL)
        (asserts! (> (get current-participants pool-data) u0) ERR_NO_PARTICIPANTS)
        (asserts! (is-none (get winner pool-data)) ERR_POOL_NOT_READY)
        
        (let ((winner-index (mod (+ block-height pool-id) (get current-participants pool-data)))
              (winner-principal (unwrap! (get-participant-by-index pool-id winner-index) ERR_NO_PARTICIPANTS))
              (prize-amount (unwrap! (calculate-winner-prize pool-id) ERR_INVALID_POOL))
              (fee-amount (- (get total-pool pool-data) prize-amount)))
            
            (try! (as-contract (stx-transfer? prize-amount tx-sender winner-principal)))
            (if (> fee-amount u0)
                (try! (as-contract (stx-transfer? fee-amount tx-sender CONTRACT_OWNER)))
                true
            )
            
            (map-set prize-pools pool-id (merge pool-data {
                is-active: false,
                winner: (some winner-principal)
            }))
            
            (ok {winner: winner-principal, prize: prize-amount, index: winner-index})
        )
    )
)