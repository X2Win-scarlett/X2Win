//! Soft-trim scan scheduling, independent of Windows or a GPU.
//!
//! The host clock starts near zero for each process. An absent scan cannot
//! use zero as its timestamp: that would suppress the first scan for a minute.
//! After the first scan, empty or unproductive lists retain the normal full
//! backoff; only an exhausted list that reclaimed bytes retries sooner.

pub(crate) fn list_due(
    exhausted: bool,
    reclaimed: bool,
    made_at: Option<u64>,
    now_ms: u64,
    full_wait_ms: u64,
    retry_wait_ms: u64,
) -> bool {
    let Some(made_at) = made_at else { return true };
    let age = now_ms.saturating_sub(made_at);
    age >= full_wait_ms || (exhausted && reclaimed && age >= retry_wait_ms)
}

#[cfg(test)]
mod tests {
    use super::list_due;
    const FULL: u64 = 60_000;
    const RETRY: u64 = 5_000;

    #[test]
    fn first_scan_is_due_even_during_the_first_process_minute() {
        for now in [0, 1, 10_000, 59_999] {
            assert!(list_due(true, false, None, now, FULL, RETRY));
        }
    }

    #[test]
    fn a_scan_made_at_zero_is_distinct_from_no_scan() {
        assert!(!list_due(true, false, Some(0), 0, FULL, RETRY));
        assert!(!list_due(true, false, Some(0), 59_999, FULL, RETRY));
        assert!(list_due(true, false, Some(0), 60_000, FULL, RETRY));
    }

    #[test]
    fn unproductive_exhausted_lists_wait_the_full_backoff() {
        assert!(!list_due(true, false, Some(100), 5_100, FULL, RETRY));
        assert!(!list_due(true, false, Some(100), 60_099, FULL, RETRY));
        assert!(list_due(true, false, Some(100), 60_100, FULL, RETRY));
    }

    #[test]
    fn productive_exhausted_lists_can_retry_after_the_short_backoff() {
        assert!(!list_due(true, true, Some(100), 5_099, FULL, RETRY));
        assert!(list_due(true, true, Some(100), 5_100, FULL, RETRY));
    }

    #[test]
    fn unfinished_lists_keep_their_remaining_work_until_old() {
        assert!(!list_due(false, true, Some(100), 5_100, FULL, RETRY));
        assert!(!list_due(false, true, Some(100), 60_099, FULL, RETRY));
        assert!(list_due(false, true, Some(100), 60_100, FULL, RETRY));
    }

    #[test]
    fn clock_going_back_does_not_turn_into_an_expired_list() {
        assert!(!list_due(true, true, Some(100), 99, FULL, RETRY));
    }
}
