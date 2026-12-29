//! One local tracker per independent trial attempt.
#![cfg(debug_assertions)]

use super::trial_input::{FormationRef, QueueRef, SourcePair, SourceProvenance, TrialInputV1};
use super::{Action, InputIntent};
use std::num::NonZeroU64;

#[derive(Clone, Copy, Debug, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub(crate) enum AppendKind {
    Original,
    Retry,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum ObservationError {
    UnexpectedFormation,
    UnknownRoot,
    UnexpectedKind,
    Capacity,
    UnmatchedCompletion,
}

#[derive(Clone, Copy)]
pub(crate) struct Formation {
    pub(crate) event: u8,
    pub(crate) root: FormationRef,
    pub(crate) intent: InputIntent,
    pub(crate) confirmed_tick: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum AppendResult {
    NotAppended,
    Appended,
}

#[derive(Clone, Copy)]
pub(crate) struct Attempt {
    pub(crate) root: FormationRef,
    pub(crate) occurrence: QueueRef,
    pub(crate) kind: AppendKind,
    // None means no after-call observation. Completion order is independent of invocation order.
    pub(crate) completion: Option<(usize, AppendResult)>,
}

pub(crate) struct OccurrenceTracker<const N: usize> {
    roots: [Option<Formation>; 5],
    attempts: [Option<Attempt>; N],
    started: usize,
    finished: usize,
    first_error: Option<ObservationError>,
}

impl<const N: usize> OccurrenceTracker<N> {
    pub(crate) fn new() -> Self {
        Self {
            roots: [None; 5],
            attempts: [None; N],
            started: 0,
            finished: 0,
            first_error: None,
        }
    }

    fn gap<T>(&mut self, error: ObservationError) -> Result<T, ObservationError> {
        self.first_error.get_or_insert(error);
        Err(error)
    }

    /// Called once at the genuine authored offer. Eligibility is checked independently.
    pub(crate) fn form(
        &mut self,
        event: u8,
        intent: InputIntent,
        confirmed_tick: u64,
    ) -> Result<FormationRef, ObservationError> {
        let index = self.formations().count();
        if index >= self.roots.len()
            || usize::from(event) != index
            || intent.action != Action::Move(1)
            || self
                .formations()
                .any(|f| f.intent.epoch == intent.epoch && f.intent.sequence == intent.sequence)
        {
            return self.gap(ObservationError::UnexpectedFormation);
        }
        let root = FormationRef::new(NonZeroU64::MIN.saturating_add(index as u64));
        self.roots[index] = Some(Formation {
            event,
            root,
            intent,
            confirmed_tick,
        });
        Ok(root)
    }

    /// Only for actual original or retry calls. Scheduled copies retain their source pair.
    pub(crate) fn begin_append(
        &mut self,
        root: FormationRef,
        kind: AppendKind,
    ) -> Result<TrialInputV1, ObservationError> {
        let Some(formed) = self
            .roots
            .iter()
            .flatten()
            .find(|f| f.root == root)
            .copied()
        else {
            return self.gap(ObservationError::UnknownRoot);
        };
        let started = self.attempts().any(|a| a.root == root);
        if started != (kind == AppendKind::Retry) {
            return self.gap(ObservationError::UnexpectedKind);
        }
        if self.started == N {
            return self.gap(ObservationError::Capacity);
        }
        let occurrence = QueueRef::new(NonZeroU64::MIN.saturating_add(self.started as u64));
        self.attempts[self.started] = Some(Attempt {
            root,
            occurrence,
            kind,
            completion: None,
        });
        self.started += 1;
        Ok(TrialInputV1::new(
            formed.intent,
            SourceProvenance {
                event: formed.event,
                kind,
                pair: SourcePair {
                    formation: root,
                    occurrence,
                },
            },
        ))
    }

    /// Use the actual local result and the reference pair carried by this invocation.
    /// Appended requires the successful append observation and never means delivery.
    pub(crate) fn finish_append(
        &mut self,
        root: FormationRef,
        occurrence: QueueRef,
        intent: InputIntent,
        kind: AppendKind,
        result: AppendResult,
    ) -> Result<(), ObservationError> {
        let Ok(index) = usize::try_from(occurrence.get() - 1) else {
            return self.gap(ObservationError::UnmatchedCompletion);
        };
        let Some(attempt) = self.attempts.get(index).copied().flatten() else {
            return self.gap(ObservationError::UnmatchedCompletion);
        };
        if attempt.root != root
            || attempt.occurrence != occurrence
            || attempt.kind != kind
            || attempt.completion.is_some()
            || !self
                .formations()
                .any(|f| f.root == root && f.intent == intent)
        {
            return self.gap(ObservationError::UnmatchedCompletion);
        }
        self.finished += 1;
        self.attempts[index] = Some(Attempt {
            completion: Some((self.finished, result)),
            ..attempt
        });
        Ok(())
    }

    pub(crate) fn formations(&self) -> impl Iterator<Item = &Formation> {
        self.roots.iter().flatten()
    }

    pub(crate) fn attempts(&self) -> impl Iterator<Item = &Attempt> {
        self.attempts[..self.started].iter().flatten()
    }

    /// Local accounting only. NotAppended is a known result, never a successful append.
    /// An independent observer must still reconcile the real calls and successful rows.
    pub(crate) fn all_calls_accounted_for(&self) -> bool {
        self.first_error.is_none()
            && self.finished == self.started
            && self.formations().count() == self.roots.len()
            && self.formations().all(|f| {
                self.attempts()
                    .any(|a| a.root == f.root && a.kind == AppendKind::Original)
            })
    }

    pub(crate) fn first_error(&self) -> Option<ObservationError> {
        self.first_error
    }
}
