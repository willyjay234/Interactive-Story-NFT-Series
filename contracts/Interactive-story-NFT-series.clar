(define-non-fungible-token story-nft uint)

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-token-owner (err u101))
(define-constant err-invalid-chapter (err u102))
(define-constant err-voting-closed (err u103))
(define-constant err-already-voted (err u104))
(define-constant err-insufficient-balance (err u105))
(define-constant err-invalid-option (err u106))
(define-constant err-no-revenue (err u107))

(define-data-var next-token-id uint u1)
(define-data-var next-chapter-id uint u1)
(define-data-var mint-price uint u1000000)
(define-data-var revenue-pool uint u0)
(define-data-var total-voting-weight uint u0)

(define-map token-owners uint principal)
(define-map token-metadata uint {title: (string-ascii 64), chapter: uint, minted-at: uint})

(define-map chapters uint {
    title: (string-ascii 128),
    description: (string-ascii 512),
    options: (list 4 (string-ascii 256)),
    voting-end: uint,
    total-votes: uint,
    option-votes: (list 4 uint),
    winner: (optional uint),
    created-by: principal
})

(define-map chapter-votes {chapter: uint, voter: principal} {option: uint, weight: uint})
(define-map user-voting-participation principal uint)
(define-map user-revenue-claimed principal uint)

(define-public (mint-nft (recipient principal) (title (string-ascii 64)))
    (let ((token-id (var-get next-token-id)))
        (try! (stx-transfer? (var-get mint-price) tx-sender contract-owner))
        (try! (nft-mint? story-nft token-id recipient))
        (map-set token-owners token-id recipient)
        (map-set token-metadata token-id {
            title: title,
            chapter: u0,
            minted-at: stacks-block-height
        })
        (var-set next-token-id (+ token-id u1))
        (var-set revenue-pool (+ (var-get revenue-pool) (var-get mint-price)))
        (ok token-id)
    )
)

(define-public (create-chapter 
    (title (string-ascii 128))
    (description (string-ascii 512))
    (options (list 4 (string-ascii 256)))
    (voting-duration uint)
)
    (let ((chapter-id (var-get next-chapter-id)))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (>= (len options) u2) err-invalid-option)
        (map-set chapters chapter-id {
            title: title,
            description: description,
            options: options,
            voting-end: (+ stacks-block-height voting-duration),
            total-votes: u0,
            option-votes: (list u0 u0 u0 u0),
            winner: none,
            created-by: tx-sender
        })
        (var-set next-chapter-id (+ chapter-id u1))
        (ok chapter-id)
    )
)

(define-public (vote-on-chapter (chapter-id uint) (option uint))
    (let (
        (chapter (unwrap! (map-get? chapters chapter-id) err-invalid-chapter))
        (voter-tokens (get-user-token-count tx-sender))
        (vote-key {chapter: chapter-id, voter: tx-sender})
    )
        (asserts! (> voter-tokens u0) err-not-token-owner)
        (asserts! (< stacks-block-height (get voting-end chapter)) err-voting-closed)
        (asserts! (< option (len (get options chapter))) err-invalid-option)
        (asserts! (is-none (map-get? chapter-votes vote-key)) err-already-voted)
        
        (let (
            (new-total-votes (+ (get total-votes chapter) voter-tokens))
            (current-option-votes (get option-votes chapter))
            (updated-option-votes (update-option-at-index current-option-votes option voter-tokens))
        )
            (map-set chapter-votes vote-key {option: option, weight: voter-tokens})
            (map-set chapters chapter-id (merge chapter {
                total-votes: new-total-votes,
                option-votes: updated-option-votes
            }))
            (map-set user-voting-participation tx-sender 
                (+ (default-to u0 (map-get? user-voting-participation tx-sender)) voter-tokens))
            (var-set total-voting-weight (+ (var-get total-voting-weight) voter-tokens))
            (ok true)
        )
    )
)

(define-public (finalize-chapter (chapter-id uint))
    (let ((chapter (unwrap! (map-get? chapters chapter-id) err-invalid-chapter)))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (>= stacks-block-height (get voting-end chapter)) err-voting-closed)
        (asserts! (is-none (get winner chapter)) err-voting-closed)
        
        (let ((winning-option (get-winning-option (get option-votes chapter))))
            (map-set chapters chapter-id (merge chapter {winner: (some winning-option)}))
            (ok winning-option)
        )
    )
)

(define-public (claim-revenue-share)
    (let (
        (user-participation (default-to u0 (map-get? user-voting-participation tx-sender)))
        (total-weight (var-get total-voting-weight))
        (total-revenue (var-get revenue-pool))
        (already-claimed (default-to u0 (map-get? user-revenue-claimed tx-sender)))
    )
        (asserts! (> user-participation u0) err-no-revenue)
        (asserts! (> total-weight u0) err-no-revenue)
        (asserts! (> total-revenue u0) err-no-revenue)
        
        (let (
            (user-share (/ (* total-revenue user-participation) total-weight))
            (claimable-amount (- user-share already-claimed))
        )
            (asserts! (> claimable-amount u0) err-no-revenue)
            (try! (as-contract (stx-transfer? claimable-amount tx-sender tx-sender)))
            (map-set user-revenue-claimed tx-sender user-share)
            (var-set revenue-pool (- total-revenue claimable-amount))
            (ok claimable-amount)
        )
    )
)

(define-public (transfer-nft (token-id uint) (sender principal) (recipient principal))
    (begin
        (asserts! (is-eq tx-sender sender) err-not-token-owner)
        (try! (nft-transfer? story-nft token-id sender recipient))
        (map-set token-owners token-id recipient)
        (ok true)
    )
)

(define-public (set-mint-price (new-price uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set mint-price new-price)
        (ok true)
    )
)

(define-read-only (get-token-owner (token-id uint))
    (ok (nft-get-owner? story-nft token-id))
)

(define-read-only (get-token-metadata (token-id uint))
    (map-get? token-metadata token-id)
)

(define-read-only (get-chapter (chapter-id uint))
    (map-get? chapters chapter-id)
)

(define-read-only (get-user-vote (chapter-id uint) (user principal))
    (map-get? chapter-votes {chapter: chapter-id, voter: user})
)

(define-read-only (get-user-token-count (user principal))
    (get count (fold check-token-ownership (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20) {user: user, count: u0}))
)

(define-read-only (get-user-voting-participation (user principal))
    (default-to u0 (map-get? user-voting-participation user))
)

(define-read-only (get-user-revenue-share (user principal))
    (let (
        (user-participation (default-to u0 (map-get? user-voting-participation user)))
        (total-weight (var-get total-voting-weight))
        (total-revenue (var-get revenue-pool))
    )
        (if (and (> user-participation u0) (> total-weight u0))
            (/ (* total-revenue user-participation) total-weight)
            u0
        )
    )
)

(define-read-only (get-contract-stats)
    {
        next-token-id: (var-get next-token-id),
        next-chapter-id: (var-get next-chapter-id),
        mint-price: (var-get mint-price),
        revenue-pool: (var-get revenue-pool),
        total-voting-weight: (var-get total-voting-weight)
    }
)

(define-private (check-token-ownership (token-id uint) (data {user: principal, count: uint}))
    (if (is-eq (some (get user data)) (nft-get-owner? story-nft token-id))
        {user: (get user data), count: (+ (get count data) u1)}
        data
    )
)

(define-private (update-option-at-index (vote-list (list 4 uint)) (option uint) (weight uint))
    (if (is-eq option u0)
        (list (+ (unwrap-panic (element-at vote-list u0)) weight) 
              (unwrap-panic (element-at vote-list u1))
              (unwrap-panic (element-at vote-list u2))
              (unwrap-panic (element-at vote-list u3)))
        (if (is-eq option u1)
            (list (unwrap-panic (element-at vote-list u0))
                  (+ (unwrap-panic (element-at vote-list u1)) weight)
                  (unwrap-panic (element-at vote-list u2))
                  (unwrap-panic (element-at vote-list u3)))
            (if (is-eq option u2)
                (list (unwrap-panic (element-at vote-list u0))
                      (unwrap-panic (element-at vote-list u1))
                      (+ (unwrap-panic (element-at vote-list u2)) weight)
                      (unwrap-panic (element-at vote-list u3)))
                (list (unwrap-panic (element-at vote-list u0))
                      (unwrap-panic (element-at vote-list u1))
                      (unwrap-panic (element-at vote-list u2))
                      (+ (unwrap-panic (element-at vote-list u3)) weight)))))
)

(define-private (get-winning-option (option-votes (list 4 uint)))
    (get index (fold compare-votes option-votes {max-votes: u0, index: u0, current-index: u0}))
)

(define-private (compare-votes (votes uint) (data {max-votes: uint, index: uint, current-index: uint}))
    (if (> votes (get max-votes data))
        {max-votes: votes, index: (get current-index data), current-index: (+ (get current-index data) u1)}
        {max-votes: (get max-votes data), index: (get index data), current-index: (+ (get current-index data) u1)}
    )
)
