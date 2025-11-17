(define-constant err-unauthorized u100)
(define-constant err-proposal-not-found u101)
(define-constant err-proposal-closed u102)
(define-constant err-already-voted u103)
(define-constant err-no-voting-power u104)
(define-constant err-quorum-not-met u105)

(define-data-var member-counter uint u0)
(define-data-var proposal-counter uint u0)

(define-constant min-quorum u1)

(define-map members
  { account: principal }
  {
    id: uint,
    voting-power: uint,
    joined-at: uint,
    active: bool
  }
)

(define-map proposals
  { id: uint }
  {
    creator: principal,
    title: (buff 80),
    description: (buff 400),
    created-at: uint,
    start-height: uint,
    end-height: uint,
    for-votes: uint,
    against-votes: uint,
    executed: bool,
    canceled: bool
  }
)

(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  {
    support: bool,
    voting-power: uint
  }
)

(define-public (join-dao)
  (match (map-get? members { account: tx-sender })
    existing
    (ok false)
    (begin
      (var-set member-counter (+ u1 (var-get member-counter)))
      (let
        (
          (member-id (var-get member-counter))
        )
        (map-insert members
          { account: tx-sender }
          {
            id: member-id,
            voting-power: u1,
            joined-at: stacks-block-height,
            active: true
          }
        )
        (ok true)
      )
    )
  )
)

(define-public (set-member-active
    (account principal)
    (active bool)
  )
  (if (is-eq tx-sender (as-contract tx-sender))
      (match (map-get? members { account: account })
        member
        (begin
          (map-set members
            { account: account }
            (merge member { active: active })
          )
          (ok true)
        )
        (err err-unauthorized)
      )
      (err err-unauthorized)
  )
)

(define-read-only (get-member
    (account principal)
  )
  (map-get? members { account: account })
)

(define-read-only (get-member-count)
  (var-get member-counter)
)

(define-public (create-proposal
    (title (buff 80))
    (description (buff 400))
    (voting-period uint)
  )
  (match (map-get? members { account: tx-sender })
    member
    (if (get active member)
        (let
          (
            (start stacks-block-height)
            (end (+ stacks-block-height voting-period))
          )
          (var-set proposal-counter (+ u1 (var-get proposal-counter)))
          (let
            (
              (proposal-id (var-get proposal-counter))
            )
            (map-insert proposals
              { id: proposal-id }
              {
                creator: tx-sender,
                title: title,
                description: description,
                created-at: stacks-block-height,
                start-height: start,
                end-height: end,
                for-votes: u0,
                against-votes: u0,
                executed: false,
                canceled: false
              }
            )
            (ok proposal-id)
          )
        )
        (err err-unauthorized)
    )
    (err err-unauthorized)
  )
)

(define-read-only (get-proposal
    (proposal-id uint)
  )
  (map-get? proposals { id: proposal-id })
)

(define-read-only (get-proposal-count)
  (var-get proposal-counter)
)

(define-read-only (get-proposal-status
    (proposal-id uint)
  )
  (match (map-get? proposals { id: proposal-id })
    proposal
    (let
      (
        (now stacks-block-height)
        (started (>= now (get start-height proposal)))
        (ended (> now (get end-height proposal)))
      )
      (some { started: started, ended: ended })
    )
    none
  )
)

(define-public (vote
    (proposal-id uint)
    (support bool)
  )
  (match (map-get? proposals { id: proposal-id })
    proposal
    (if (and (not (get executed proposal)) (not (get canceled proposal)))
        (let
          (
            (now stacks-block-height)
          )
          (if (and (>= now (get start-height proposal)) (<= now (get end-height proposal)))
              (match (map-get? members { account: tx-sender })
                member
                (if (and (get active member) (> (get voting-power member) u0))
                    (match (map-get? proposal-votes { proposal-id: proposal-id, voter: tx-sender })
                      existing
                      (err err-already-voted)
                      (let
                        (
                          (power (get voting-power member))
                        )
                        (map-insert proposal-votes
                          { proposal-id: proposal-id, voter: tx-sender }
                          { support: support, voting-power: power }
                        )
                        (if support
                            (map-set proposals
                              { id: proposal-id }
                              (merge proposal { for-votes: (+ (get for-votes proposal) power) })
                            )
                            (map-set proposals
                              { id: proposal-id }
                              (merge proposal { against-votes: (+ (get against-votes proposal) power) })
                            )
                        )
                        (ok true)
                      )
                    )
                    (err err-no-voting-power)
                )
                (err err-unauthorized)
              )
              (err err-proposal-closed)
          )
        )
        (err err-proposal-closed)
    )
    (err err-proposal-not-found)
  )
)

(define-read-only (get-vote
    (proposal-id uint)
    (voter principal)
  )
  (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-proposal-tallies
    (proposal-id uint)
  )
  (match (map-get? proposals { id: proposal-id })
    proposal
    (some { for: (get for-votes proposal), against: (get against-votes proposal) })
    none
  )
)

(define-public (cancel-proposal
    (proposal-id uint)
  )
  (match (map-get? proposals { id: proposal-id })
    proposal
    (if (is-eq (get creator proposal) tx-sender)
        (if (and (not (get executed proposal)) (not (get canceled proposal)))
            (begin
              (map-set proposals
                { id: proposal-id }
                (merge proposal { canceled: true })
              )
              (ok true)
            )
            (err err-proposal-closed)
        )
        (err err-unauthorized)
    )
    (err err-proposal-not-found)
  )
)

(define-public (execute-proposal
    (proposal-id uint)
  )
  (match (map-get? proposals { id: proposal-id })
    proposal
    (if (and (not (get executed proposal)) (not (get canceled proposal)))
        (let
          (
            (now stacks-block-height)
          )
          (if (> now (get end-height proposal))
              (let
                (
                  (total (+ (get for-votes proposal) (get against-votes proposal)))
                )
                (if (>= total min-quorum)
                    (if (> (get for-votes proposal) (get against-votes proposal))
                        (begin
                          (map-set proposals
                            { id: proposal-id }
                            (merge proposal { executed: true })
                          )
                          (ok true)
                        )
                        (err err-quorum-not-met)
                    )
                    (err err-quorum-not-met)
                )
              )
              (err err-proposal-closed)
          )
        )
        (err err-proposal-closed)
    )
    (err err-proposal-not-found)
  )
)

(define-read-only (get-current-height)
  stacks-block-height
)
