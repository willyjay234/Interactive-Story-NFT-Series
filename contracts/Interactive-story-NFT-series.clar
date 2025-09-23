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
(define-constant err-achievement-locked (err u108))
(define-constant err-milestone-not-reached (err u109))
(define-constant err-badge-already-claimed (err u110))
(define-constant err-insufficient-achievements (err u111))

(define-data-var next-token-id uint u1)
(define-data-var next-chapter-id uint u1)
(define-data-var mint-price uint u1000000)
(define-data-var revenue-pool uint u0)
(define-data-var total-voting-weight uint u0)
(define-data-var next-badge-id uint u1)
(define-data-var story-milestones-unlocked uint u0)
(define-data-var achievement-bonus-multiplier uint u150)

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

(define-map user-achievements principal {
    total-votes: uint,
    consecutive-votes: uint,
    winning-predictions: uint,
    early-voter-count: uint,
    story-contributor-level: uint,
    last-activity-block: uint
})

(define-map story-milestones uint {
    chapter-threshold: uint,
    votes-threshold: uint,
    participants-threshold: uint,
    reward-multiplier: uint,
    unlocked: bool,
    unlock-block: uint
})

(define-map user-badges {user: principal, badge-type: (string-ascii 32)} {
    earned-at: uint,
    badge-id: uint,
    rarity: (string-ascii 16),
    bonus-weight: uint
})

(define-map exclusive-nft-variants uint {
    base-token-id: uint,
    variant-name: (string-ascii 64),
    achievement-required: (string-ascii 32),
    min-level: uint,
    owner: (optional principal),
    minted: bool
})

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
            (update-user-achievements tx-sender chapter-id option)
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

(define-public (claim-achievement-badge (badge-type (string-ascii 32)))
    (let (
        (user-stats (get-user-achievements tx-sender))
        (badge-key {user: tx-sender, badge-type: badge-type})
        (badge-id (var-get next-badge-id))
        (current-block stacks-block-height)
    )
        (asserts! (is-none (map-get? user-badges badge-key)) err-badge-already-claimed)
        (asserts! (check-badge-eligibility badge-type user-stats) err-insufficient-achievements)
        
        (let (
            (badge-info (get-badge-info badge-type))
            (rarity (get rarity badge-info))
            (bonus-weight (get bonus-weight badge-info))
        )
            (map-set user-badges badge-key {
                earned-at: current-block,
                badge-id: badge-id,
                rarity: rarity,
                bonus-weight: bonus-weight
            })
            (var-set next-badge-id (+ badge-id u1))
            (ok badge-id)
        )
    )
)

(define-public (unlock-exclusive-nft (variant-id uint))
    (let (
        (variant (unwrap! (map-get? exclusive-nft-variants variant-id) err-achievement-locked))
        (user-stats (get-user-achievements tx-sender))
        (required-achievement (get achievement-required variant))
        (min-level (get min-level variant))
    )
        (asserts! (not (get minted variant)) err-badge-already-claimed)
        (asserts! (check-achievement-level required-achievement user-stats min-level) err-insufficient-achievements)
        
        (let (
            (base-token-id (get base-token-id variant))
            (variant-name (get variant-name variant))
        )
            (map-set exclusive-nft-variants variant-id (merge variant {
                owner: (some tx-sender),
                minted: true
            }))
            (try! (nft-mint? story-nft (+ base-token-id u10000) tx-sender))
            (map-set token-owners (+ base-token-id u10000) tx-sender)
            (map-set token-metadata (+ base-token-id u10000) {
                title: variant-name,
                chapter: u999,
                minted-at: stacks-block-height
            })
            (ok (+ base-token-id u10000))
        )
    )
)

(define-public (create-story-milestone 
    (milestone-id uint)
    (chapter-threshold uint)
    (votes-threshold uint)
    (participants-threshold uint)
    (reward-multiplier uint)
)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set story-milestones milestone-id {
            chapter-threshold: chapter-threshold,
            votes-threshold: votes-threshold,
            participants-threshold: participants-threshold,
            reward-multiplier: reward-multiplier,
            unlocked: false,
            unlock-block: u0
        })
        (ok milestone-id)
    )
)

(define-public (unlock-story-milestone (milestone-id uint))
    (let (
        (milestone (unwrap! (map-get? story-milestones milestone-id) err-milestone-not-reached))
        (current-chapters (var-get next-chapter-id))
        (current-votes (var-get total-voting-weight))
    )
        (asserts! (not (get unlocked milestone)) err-badge-already-claimed)
        (asserts! (>= current-chapters (get chapter-threshold milestone)) err-milestone-not-reached)
        (asserts! (>= current-votes (get votes-threshold milestone)) err-milestone-not-reached)
        
        (map-set story-milestones milestone-id (merge milestone {
            unlocked: true,
            unlock-block: stacks-block-height
        }))
        (var-set story-milestones-unlocked (+ (var-get story-milestones-unlocked) u1))
        (var-set achievement-bonus-multiplier (+ (var-get achievement-bonus-multiplier) (get reward-multiplier milestone)))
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
        total-voting-weight: (var-get total-voting-weight),
        story-milestones-unlocked: (var-get story-milestones-unlocked),
        achievement-bonus-multiplier: (var-get achievement-bonus-multiplier)
    }
)

(define-read-only (get-user-achievements (user principal))
    (default-to {
        total-votes: u0,
        consecutive-votes: u0,
        winning-predictions: u0,
        early-voter-count: u0,
        story-contributor-level: u0,
        last-activity-block: u0
    } (map-get? user-achievements user))
)

(define-read-only (get-user-badge (user principal) (badge-type (string-ascii 32)))
    (map-get? user-badges {user: user, badge-type: badge-type})
)

(define-read-only (get-story-milestone (milestone-id uint))
    (map-get? story-milestones milestone-id)
)

(define-read-only (get-exclusive-variant (variant-id uint))
    (map-get? exclusive-nft-variants variant-id)
)

(define-read-only (calculate-enhanced-voting-weight (user principal))
    (let (
        (base-tokens (get-user-token-count user))
        (user-stats (get-user-achievements user))
        (bonus-multiplier (if (> (get story-contributor-level user-stats) u0)
            (+ u100 (* (get story-contributor-level user-stats) u25))
            u100))
    )
        (/ (* base-tokens bonus-multiplier) u100)
    )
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

(define-private (update-user-achievements (user principal) (chapter-id uint) (option uint))
    (let (
        (current-stats (get-user-achievements user))
        (is-early-vote (< stacks-block-height (+ (unwrap-panic (get voting-end (map-get? chapters chapter-id))) u50)))
        (new-total (+ (get total-votes current-stats) u1))
        (new-consecutive (if (< (- stacks-block-height (get last-activity-block current-stats)) u144)
            (+ (get consecutive-votes current-stats) u1)
            u1))
        (new-early-count (if is-early-vote
            (+ (get early-voter-count current-stats) u1)
            (get early-voter-count current-stats)))
        (new-level (calculate-contributor-level new-total new-consecutive (get winning-predictions current-stats)))
    )
        (map-set user-achievements user {
            total-votes: new-total,
            consecutive-votes: new-consecutive,
            winning-predictions: (get winning-predictions current-stats),
            early-voter-count: new-early-count,
            story-contributor-level: new-level,
            last-activity-block: stacks-block-height
        })
    )
)

(define-private (calculate-contributor-level (total-votes uint) (consecutive uint) (winning uint))
    (let (
        (vote-score (/ total-votes u5))
        (consistency-score (/ consecutive u3))
        (accuracy-score (/ winning u2))
    )
        (+ vote-score consistency-score accuracy-score)
    )
)

(define-private (check-badge-eligibility (badge-type (string-ascii 32)) (stats {total-votes: uint, consecutive-votes: uint, winning-predictions: uint, early-voter-count: uint, story-contributor-level: uint, last-activity-block: uint}))
    (if (is-eq badge-type "early-adopter")
        (>= (get early-voter-count stats) u5)
        (if (is-eq badge-type "consistent-voter")
            (>= (get consecutive-votes stats) u10)
            (if (is-eq badge-type "story-architect")
                (>= (get total-votes stats) u25)
                (if (is-eq badge-type "prediction-master")
                    (>= (get winning-predictions stats) u10)
                    false))))
)

(define-private (get-badge-info (badge-type (string-ascii 32)))
    (if (is-eq badge-type "early-adopter")
        {rarity: "common", bonus-weight: u10}
        (if (is-eq badge-type "consistent-voter")
            {rarity: "rare", bonus-weight: u25}
            (if (is-eq badge-type "story-architect")
                {rarity: "epic", bonus-weight: u50}
                (if (is-eq badge-type "prediction-master")
                    {rarity: "legendary", bonus-weight: u100}
                    {rarity: "common", bonus-weight: u5}))))
)

(define-private (check-achievement-level (achievement-type (string-ascii 32)) (stats {total-votes: uint, consecutive-votes: uint, winning-predictions: uint, early-voter-count: uint, story-contributor-level: uint, last-activity-block: uint}) (min-level uint))
    (if (is-eq achievement-type "story-contributor")
        (>= (get story-contributor-level stats) min-level)
        (if (is-eq achievement-type "early-voter")
            (>= (get early-voter-count stats) min-level)
            (if (is-eq achievement-type "vote-master")
                (>= (get total-votes stats) min-level)
                false)))
)
