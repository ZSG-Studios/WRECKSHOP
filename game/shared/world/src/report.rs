use std::fmt::Write;

use bevy_transform::components::Transform;

use crate::{Kind, ObjectWorld, Realm, WorldEvent};

/// The first line where two reports disagree. Lines count from 1.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Difference {
    pub line: usize,
    pub expected: Option<String>,
    pub actual: Option<String>,
}

pub fn first_difference(expected: &[String], actual: &[String]) -> Option<Difference> {
    (0..expected.len().max(actual.len()))
        .find(|&index| expected.get(index) != actual.get(index))
        .map(|index| Difference {
            line: index + 1,
            expected: expected.get(index).cloned(),
            actual: actual.get(index).cloned(),
        })
}

impl ObjectWorld {
    /// Events in commit order, then objects in ID order, as of the last update.
    /// Leaves out epochs, slots and generations, which may differ between runs.
    pub fn report(&self) -> Vec<String> {
        let realm = match self.realm() {
            Realm::Client => "client",
            Realm::Server => "server",
        };
        let mut lines = vec![format!("world {} {realm}", self.id().0)];
        lines.extend(self.events().iter().map(event_line));
        lines.extend(self.records().map(|(record, pose)| {
            let kind = match record.kind {
                Kind::Prop => "prop",
                Kind::Marker => "marker",
            };
            let mut line = format!(
                "object {} {kind} owner {} parent ",
                record.id, record.owner.0
            );
            match record.parent {
                Some(parent) => line += &parent.to_string(),
                None => line += "none",
            }
            push_transform(&mut line, "local", &record.local);
            push_transform(&mut line, "world", &pose.compute_transform());
            line
        }));
        lines
    }
}

fn event_line(event: &WorldEvent) -> String {
    match event {
        WorldEvent::Created { id, parent: None } => format!("event created {id}"),
        WorldEvent::Created {
            id,
            parent: Some(parent),
        } => format!("event created {id} parent {parent}"),
        WorldEvent::Reparented { id, parent } => format!("event reparented {id} parent {parent}"),
        WorldEvent::Detached { id, from } => format!("event detached {id} from {from}"),
        WorldEvent::Moved { id } => format!("event moved {id}"),
        WorldEvent::Destroyed { id } => format!("event destroyed {id}"),
    }
}

fn push_transform(line: &mut String, label: &str, transform: &Transform) {
    push_values(line, label, &transform.translation.to_array());
    push_values(line, "rotation", &transform.rotation.to_array());
    push_values(line, "scale", &transform.scale.to_array());
}

fn push_values(line: &mut String, label: &str, values: &[f32]) {
    write!(line, " {label}").expect("writing to a string cannot fail");
    for value in values {
        // Adding zero turns -0 into 0, which are equal but print differently.
        write!(line, " {}", value + 0.0).expect("writing to a string cannot fail");
    }
}
