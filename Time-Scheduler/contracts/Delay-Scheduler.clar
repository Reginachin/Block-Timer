;; ChronoVault - Advanced Time-Locked STX Transfer Protocol Smart Contract
;;
;; ChronoVault is a sophisticated decentralized escrow protocol that enables secure scheduling 
;; of future STX transfers on the Stacks blockchain. Users can lock STX tokens in escrow with 
;; automatic execution at predetermined block heights, providing trustless time-delayed payments, 
;; savings plans, and automated treasury management. The protocol features comprehensive security 
;; validations, flexible cancellation policies, emergency controls, and detailed transfer lifecycle 
;; tracking for both individual users and institutional applications.

;; ERROR CONSTANTS

(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INVALID-TARGET-BLOCK (err u101))
(define-constant ERR-INSUFFICIENT-BALANCE (err u102))
(define-constant ERR-TRANSFER-NOT-FOUND (err u103))
(define-constant ERR-ALREADY-EXECUTED (err u104))
(define-constant ERR-EXECUTION-TOO-EARLY (err u105))
(define-constant ERR-TRANSFER-FAILURE (err u106))
(define-constant ERR-INVALID-RECIPIENT (err u107))
(define-constant ERR-INVALID-TRANSFER-ID (err u108))
(define-constant ERR-SELF-TRANSFER-PROHIBITED (err u109))
(define-constant ERR-INVALID-MEMO (err u110))

;; CONFIGURATION CONSTANTS

;; Minimum number of blocks that must pass before a transfer can be executed
(define-constant minimum-block-delay u1)

;; Maximum length for transfer memo strings
(define-constant max-memo-length u34)

;; STATE VARIABLES

;; Current protocol administrator with full system privileges
(define-data-var contract-administrator principal tx-sender)

;; Incremental counter for generating unique transfer identifiers
(define-data-var next-transfer-id uint u0)

;; Optional protocol pause state for emergency situations
(define-data-var protocol-paused bool false)

;; DATA STRUCTURES

;; Primary registry storing all scheduled transfer records
(define-map time-locked-transfers
  { transfer-id: uint }
  {
    originator-address: principal,
    destination-address: principal,
    locked-amount: uint,
    memo-content: (optional (string-utf8 34)),
    execution-block-height: uint,
    has-been-executed: bool,
    creation-block-height: uint,
    creation-timestamp: uint
  }
)

;; Secondary index tracking transfers by originator for efficient queries
(define-map user-transfer-count
  { user-principal: principal }
  { total-transfers: uint }
)

;; ADMINISTRATIVE INTERFACE

;; Retrieve the current protocol administrator
(define-read-only (get-current-administrator)
  (ok (var-get contract-administrator))
)

;; Transfer administrative privileges to a new principal
(define-public (update-administrator (new-admin-principal principal))
  (let ((current-admin (var-get contract-administrator)))
    (asserts! (is-eq tx-sender current-admin) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-some (to-consensus-buff? new-admin-principal)) ERR-INVALID-RECIPIENT)
    (asserts! (not (is-eq new-admin-principal current-admin)) ERR-SELF-TRANSFER-PROHIBITED)
    
    (var-set contract-administrator new-admin-principal)
    (ok true)
  )
)

;; Toggle protocol pause state for emergency maintenance
(define-public (toggle-protocol-status)
  (let ((current-admin (var-get contract-administrator)))
    (asserts! (is-eq tx-sender current-admin) ERR-UNAUTHORIZED-ACCESS)
    (var-set protocol-paused (not (var-get protocol-paused)))
    (ok (var-get protocol-paused))
  )
)

;; Check if protocol is currently operational
(define-read-only (is-protocol-active)
  (ok (not (var-get protocol-paused)))
)

;; QUERY INTERFACE

;; Get total number of transfers ever created in the system
(define-read-only (get-total-transfer-count)
  (ok (var-get next-transfer-id))
)

;; Verify existence of a specific transfer by ID
(define-read-only (does-transfer-exist (transfer-id uint))
  (ok (is-some (map-get? time-locked-transfers { transfer-id: transfer-id })))
)

;; Retrieve comprehensive details for a specific transfer
(define-read-only (get-transfer-information (transfer-id uint))
  (match (map-get? time-locked-transfers { transfer-id: transfer-id })
    transfer-record (ok transfer-record)
    ERR-TRANSFER-NOT-FOUND
  )
)

;; Check if a transfer is eligible for immediate execution
(define-read-only (can-execute-transfer (transfer-id uint))
  (match (map-get? time-locked-transfers { transfer-id: transfer-id })
    transfer-record 
      (ok (and 
        (not (get has-been-executed transfer-record))
        (>= block-height (get execution-block-height transfer-record))
        (not (var-get protocol-paused))
      ))
    ERR-TRANSFER-NOT-FOUND
  )
)

;; Get execution status of a specific transfer
(define-read-only (get-execution-status (transfer-id uint))
  (match (map-get? time-locked-transfers { transfer-id: transfer-id })
    transfer-record (ok (get has-been-executed transfer-record))
    ERR-TRANSFER-NOT-FOUND
  )
)

;; Retrieve transfer details with originator verification
(define-read-only (get-user-transfer-info (transfer-id uint) (requesting-user principal))
  (match (map-get? time-locked-transfers { transfer-id: transfer-id })
    transfer-record 
      (if (is-eq (get originator-address transfer-record) requesting-user)
        (ok transfer-record)
        ERR-UNAUTHORIZED-ACCESS
      )
    ERR-TRANSFER-NOT-FOUND
  )
)

;; Get number of transfers created by a specific user
(define-read-only (get-user-transfer-statistics (user-address principal))
  (match (map-get? user-transfer-count { user-principal: user-address })
    user-stats (ok (get total-transfers user-stats))
    (ok u0)
  )
)

;; Calculate blocks remaining until transfer execution
(define-read-only (get-blocks-until-execution (transfer-id uint))
  (match (map-get? time-locked-transfers { transfer-id: transfer-id })
    transfer-record
      (let ((target-block (get execution-block-height transfer-record)))
        (if (>= block-height target-block)
          (ok u0)
          (ok (- target-block block-height))
        )
      )
    ERR-TRANSFER-NOT-FOUND
  )
)

;; TRANSFER CREATION INTERFACE

;; Create a new time-locked STX transfer with comprehensive validation
(define-public (schedule-stx-transfer 
                (recipient-principal principal) 
                (amount-to-lock uint) 
                (block-delay uint) 
                (optional-memo (optional (string-utf8 34))))
  (let 
    (
      (transfer-creator tx-sender)
      (current-transfer-id (var-get next-transfer-id))
      (target-execution-block (+ block-height block-delay))
      (current-block block-height)
      (current-user-count (default-to u0 
        (get total-transfers 
          (map-get? user-transfer-count { user-principal: transfer-creator }))))
      ;; Create a safe memo value by explicit construction
      (safe-memo-content (if (is-some optional-memo)
                          (let ((memo-str (unwrap-panic optional-memo)))
                            (if (<= (len memo-str) max-memo-length)
                              (some memo-str)
                              none))
                          none))
    )
    
    ;; Protocol operational check
    (asserts! (not (var-get protocol-paused)) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Input validation suite
    (asserts! (is-some (to-consensus-buff? recipient-principal)) ERR-INVALID-RECIPIENT)
    (asserts! (not (is-eq recipient-principal transfer-creator)) ERR-SELF-TRANSFER-PROHIBITED)
    (asserts! (>= block-delay minimum-block-delay) ERR-INVALID-TARGET-BLOCK)
    (asserts! (> amount-to-lock u0) ERR-INSUFFICIENT-BALANCE)
    (asserts! (>= (stx-get-balance transfer-creator) amount-to-lock) ERR-INSUFFICIENT-BALANCE)
    
    ;; Validate memo if provided
    (match optional-memo
      memo-string 
        (asserts! (<= (len memo-string) max-memo-length) ERR-INVALID-MEMO)
      true ;; none case is valid
    )
    
    ;; Transfer STX to contract escrow
    (try! (stx-transfer? amount-to-lock transfer-creator (as-contract tx-sender)))
    
    ;; Create comprehensive transfer record
    (map-set time-locked-transfers
      { transfer-id: current-transfer-id }
      {
        originator-address: transfer-creator,
        destination-address: recipient-principal,
        locked-amount: amount-to-lock,
        memo-content: safe-memo-content,
        execution-block-height: target-execution-block,
        has-been-executed: false,
        creation-block-height: current-block,
        creation-timestamp: burn-block-height
      }
    )
    
    ;; Update user statistics
    (map-set user-transfer-count
      { user-principal: transfer-creator }
      { total-transfers: (+ current-user-count u1) }
    )
    
    ;; Increment global transfer counter
    (var-set next-transfer-id (+ current-transfer-id u1))
    
    (ok current-transfer-id)
  )
)

;; TRANSFER EXECUTION INTERFACE

;; Execute a matured time-locked transfer
(define-public (execute-time-locked-transfer (transfer-id uint))
  (let ((total-transfers (var-get next-transfer-id)))
    (asserts! (not (var-get protocol-paused)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (< transfer-id total-transfers) ERR-INVALID-TRANSFER-ID)
    
    (let 
      (
        (transfer-details (unwrap! (map-get? time-locked-transfers { transfer-id: transfer-id }) ERR-TRANSFER-NOT-FOUND))
        (transfer-originator (get originator-address transfer-details))
        (transfer-recipient (get destination-address transfer-details))
        (escrow-amount (get locked-amount transfer-details))
        (execution-completed (get has-been-executed transfer-details))
        (required-block (get execution-block-height transfer-details))
      )
      
      ;; Execution validation checks
      (asserts! (not execution-completed) ERR-ALREADY-EXECUTED)
      (asserts! (>= block-height required-block) ERR-EXECUTION-TOO-EARLY)
      
      ;; Execute STX transfer from contract to recipient
      (try! (as-contract (stx-transfer? escrow-amount tx-sender transfer-recipient)))
      
      ;; Update transfer status to executed
      (map-set time-locked-transfers
        { transfer-id: transfer-id }
        (merge transfer-details { has-been-executed: true })
      )
      
      (ok true)
    )
  )
)

;; Batch execute multiple transfers for gas efficiency
(define-public (batch-execute-transfers (transfer-id-list (list 10 uint)))
  (let ((execution-results (map execute-time-locked-transfer transfer-id-list)))
    (ok execution-results)
  )
)

;; TRANSFER CANCELLATION INTERFACE

;; Cancel pending transfer and refund originator
(define-public (cancel-pending-transfer (transfer-id uint))
  (let ((total-transfers (var-get next-transfer-id)))
    (asserts! (< transfer-id total-transfers) ERR-INVALID-TRANSFER-ID)
    
    (let 
      (
        (transfer-details (unwrap! (map-get? time-locked-transfers { transfer-id: transfer-id }) ERR-TRANSFER-NOT-FOUND))
        (transfer-originator (get originator-address transfer-details))
        (refund-amount (get locked-amount transfer-details))
        (execution-completed (get has-been-executed transfer-details))
        (current-admin (var-get contract-administrator))
      )
      
      ;; Authorization and status validation
      (asserts! (not execution-completed) ERR-ALREADY-EXECUTED)
      (asserts! (or 
                 (is-eq tx-sender transfer-originator)
                 (is-eq tx-sender current-admin)
                ) 
                ERR-UNAUTHORIZED-ACCESS)
      
      ;; Process refund to original creator
      (try! (as-contract (stx-transfer? refund-amount tx-sender transfer-originator)))
      
      ;; Mark transfer as executed to prevent reuse
      (map-set time-locked-transfers
        { transfer-id: transfer-id }
        (merge transfer-details { has-been-executed: true })
      )
      
      (ok true)
    )
  )
)

;; Administrative emergency cancellation with full privileges
(define-public (emergency-cancel-any-transfer (transfer-id uint))
  (let 
    (
      (current-admin (var-get contract-administrator))
      (total-transfers (var-get next-transfer-id))
    )
    (asserts! (is-eq tx-sender current-admin) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (< transfer-id total-transfers) ERR-INVALID-TRANSFER-ID)
    
    (let 
      (
        (transfer-details (unwrap! (map-get? time-locked-transfers { transfer-id: transfer-id }) ERR-TRANSFER-NOT-FOUND))
        (transfer-originator (get originator-address transfer-details))
        (refund-amount (get locked-amount transfer-details))
        (execution-completed (get has-been-executed transfer-details))
      )
      
      (asserts! (not execution-completed) ERR-ALREADY-EXECUTED)
      
      ;; Execute emergency refund
      (try! (as-contract (stx-transfer? refund-amount tx-sender transfer-originator)))
      
      ;; Update transfer status
      (map-set time-locked-transfers
        { transfer-id: transfer-id }
        (merge transfer-details { has-been-executed: true })
      )
      
      (ok true)
    )
  )
)

;; CONTRACT INITIALIZATION

;; Initialize contract state with default values
(begin
  (var-set contract-administrator tx-sender)
  (var-set next-transfer-id u0)
  (var-set protocol-paused false)
)