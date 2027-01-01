use std::fmt::{Arguments, Write};

use bevy::{prelude::*, text::FontSize, ui::widget::Label};

use super::super::play::{Screen, ViewState};

const INK: Color = Color::srgb_u8(240, 247, 255);
const MUTED: Color = Color::srgb_u8(186, 206, 224);
const ACCENT: Color = Color::srgb_u8(131, 224, 255);
const PANEL: Color = Color::srgb_u8(12, 24, 37);

#[derive(Resource, Default)]
pub(super) struct ContactFlash {
    last: Option<u64>,
    remaining: f32,
}

impl ContactFlash {
    pub(super) fn active(&self) -> bool {
        self.remaining > 0.0
    }
}

#[derive(Component)]
pub(super) enum Readout {
    Mode,
    Connection,
    Status,
    Confirmation,
    Ownership,
    Contact,
    Controls,
    Cue,
}

pub(super) fn format_readout<'a>(buffer: &'a mut String, args: Arguments<'_>) -> &'a str {
    buffer.clear();
    buffer.write_fmt(args).expect("formatting into a String");
    buffer
}

fn label(text: &str, size: f32, color: Color) -> impl Bundle {
    (
        Label,
        Text::new(text),
        TextFont::from_font_size(FontSize::Px(size)),
        TextColor(color),
    )
}

pub(super) fn spawn(mut commands: Commands) {
    commands
        .spawn((
            Name::new("Session HUD"),
            Node {
                position_type: PositionType::Absolute,
                top: px(16),
                right: px(16),
                bottom: px(16),
                left: px(16),
                flex_direction: FlexDirection::Column,
                justify_content: JustifyContent::SpaceBetween,
                align_items: AlignItems::FlexStart,
                row_gap: px(10),
                ..default()
            },
        ))
        .with_children(|hud| {
            hud.spawn((
                Node {
                    flex_direction: FlexDirection::Column,
                    row_gap: px(6),
                    border_radius: BorderRadius::all(px(8)),
                    padding: UiRect::all(px(14)),
                    max_width: percent(100),
                    ..default()
                },
                BackgroundColor(PANEL),
            ))
            .with_children(|panel| {
                panel.spawn(label("WRECKSHOP", 28.0, INK));
                panel.spawn((label("Blank experience", 19.0, ACCENT), Readout::Mode));
                panel.spawn((label("", 16.0, INK), Readout::Connection));
                panel.spawn((label("", 16.0, INK), Readout::Status));
                panel.spawn((label("", 16.0, MUTED), Readout::Confirmation));
                panel.spawn((label("", 16.0, MUTED), Readout::Ownership));
                panel.spawn((label("", 16.0, MUTED), Readout::Contact));
                panel.spawn((
                    label(
                        "Sensor entry confirmed",
                        18.0,
                        Color::srgb_u8(255, 220, 114),
                    ),
                    Readout::Cue,
                    Node {
                        display: Display::None,
                        ..default()
                    },
                ));
            });

            hud.spawn((
                Node {
                    flex_direction: FlexDirection::Column,
                    row_gap: px(4),
                    border_radius: BorderRadius::all(px(8)),
                    padding: UiRect::all(px(12)),
                    max_width: percent(100),
                    ..default()
                },
                BackgroundColor(PANEL),
            ))
            .with_children(|panel| {
                panel.spawn(label("Keyboard", 17.0, ACCENT));
                panel.spawn((label("", 16.0, INK), Readout::Controls));
            });
        });
}

pub(super) fn update_contact_flash(
    time: Res<Time<Real>>,
    view: Res<ViewState>,
    mut flash: ResMut<ContactFlash>,
) {
    let cue = view.cue_id.filter(|_| view.screen == Screen::Movement);
    if cue.is_none() {
        flash.remaining = 0.0;
    } else if cue != flash.last {
        flash.remaining = 0.8;
    } else if flash.active() {
        flash.remaining = (flash.remaining - time.delta_secs()).max(0.0);
    }
    flash.last = cue;
}

pub(super) fn update(
    view: Res<ViewState>,
    flash: Res<ContactFlash>,
    mut labels: Query<(&Readout, &mut Text, &mut Node, &mut Label)>,
    mut formatted: Local<String>,
) {
    let confirmed = view
        .confirmed
        .as_ref()
        .filter(|_| view.screen == Screen::Movement);
    for (readout, mut text, mut node, mut accessible_label) in &mut labels {
        let text_value = match readout {
            Readout::Mode => match view.screen {
                Screen::Blank => "Blank experience",
                Screen::Waiting => "Movement session",
                Screen::Movement => "Movement lane",
            },
            Readout::Connection if confirmed.is_some() => "Connected",
            Readout::Connection => "",
            Readout::Status => {
                if (confirmed.is_some() && view.status == "Connected")
                    || (view.screen == Screen::Blank && view.status == "Blank experience")
                {
                    ""
                } else {
                    view.status.as_str()
                }
            }
            Readout::Confirmation => match confirmed {
                Some(state) => format_readout(
                    &mut formatted,
                    format_args!(
                        "Confirmed tick {} | X {} mm",
                        state.tick, state.position_mm[0]
                    ),
                ),
                None => "",
            },
            Readout::Ownership => match confirmed {
                Some(state) => match state.owner {
                    Some(id) => {
                        format_readout(&mut formatted, format_args!("Controller | Player {id}"))
                    }
                    None => "Controller | Unclaimed",
                },
                None => "",
            },
            Readout::Contact => match confirmed {
                Some(state) => format_readout(
                    &mut formatted,
                    format_args!("Confirmed sensor entries | {}", state.contacts),
                ),
                None => "",
            },
            Readout::Controls => match view.screen {
                Screen::Blank => "Enter opens a configured session\nI J K L orbit | U / O zoom",
                Screen::Waiting => "I J K L orbit | U / O zoom",
                Screen::Movement => {
                    "Space take control | R release\nA / D or left / right arrows move\nI J K L orbit | U / O zoom"
                }
            },
            Readout::Cue => {
                let display = if flash.active() {
                    Display::Flex
                } else {
                    Display::None
                };
                if node.display != display {
                    node.display = display;
                }
                continue;
            }
        };
        if text.0 != text_value {
            text_value.clone_into(&mut text.0);
            // Bevy refreshes the access tree on changes to the Label marker.
            accessible_label.set_changed();
        }
        let display = if text.0.is_empty() {
            Display::None
        } else {
            Display::Flex
        };
        if node.display != display {
            node.display = display;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    include!("cases/hud/hud_rejects_stale_confirmation_without_dirtying_unchanged_labels.rs");
}
