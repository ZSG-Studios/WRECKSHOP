use bevy::{
    prelude::{IVec2, Window},
    window::{PresentMode, WindowMode, WindowPosition, WindowResolution},
};

use crate::client::steady_projection::{HEIGHT, WIDTH, measure_selected_primary_projection};

#[derive(Clone, Copy)]
pub(crate) enum SteadyRole {
    A,
    B,
}

/// A projection for the separately selected Steady pair. Bounds use physical
/// desktop pixels; the decorated extent is the stock Windowed frame at this DPI.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct MeasuredPrimaryWorkArea {
    pub left: i32,
    pub top: i32,
    pub right: i32,
    pub bottom: i32,
    pub dpi: u32,
    pub decorated_outer_width: u32,
    pub decorated_outer_height: u32,
}

/// Validate the authorized shared projection against this client's own current
/// primary monitor. Call on the app thread after Winit has established its normal
/// DPI context, and before the selected primary descriptor can be materialized.
pub(in crate::client) fn verify_current_projection(
    approved: MeasuredPrimaryWorkArea,
) -> Result<MeasuredPrimaryWorkArea, &'static str> {
    let current = measure_selected_primary_projection()?;
    require_matching_projection(approved, current)
}

fn require_matching_projection(
    approved: MeasuredPrimaryWorkArea,
    current: MeasuredPrimaryWorkArea,
) -> Result<MeasuredPrimaryWorkArea, &'static str> {
    if approved != current {
        return Err("Current primary work area or frame metrics differ from approved Steady projection");
    }
    Ok(current)
}

pub(super) fn window(role: SteadyRole, work: MeasuredPrimaryWorkArea) -> Result<Window, &'static str> {
    let (position, decorations) = initial_position(role, work)?;
    Ok(Window {
        title: "WRECKSHOP".into(),
        mode: WindowMode::Windowed,
        present_mode: PresentMode::Fifo,
        resolution: WindowResolution::new(WIDTH, HEIGHT),
        position: WindowPosition::At(position),
        decorations,
        ..Default::default()
    })
}

/// The selected owner may apply these two descriptor fields to its unmaterialized
/// ordinary primary after verification, without touching an existing native window.
pub(in crate::client) fn initial_position(
    role: SteadyRole,
    work: MeasuredPrimaryWorkArea,
) -> Result<(IVec2, bool), &'static str> {
    // Without a scale override the pinned Bevy/Winit creation path requests
    // a logical size. Limit this option to a verified 1:1 physical projection.
    if work.dpi != 96 || work.decorated_outer_width < WIDTH || work.decorated_outer_height < HEIGHT {
        return Err("Original primary DPI or decorated extent is ineligible");
    }

    let width = i64::from(work.right) - i64::from(work.left);
    let height = i64::from(work.bottom) - i64::from(work.top);
    if width < 2 * i64::from(WIDTH) || height < i64::from(HEIGHT) {
        return Err("Primary work area cannot fit two physical 1280x720 clients");
    }

    let decorations = width >= 2 * i64::from(work.decorated_outer_width)
        && height >= i64::from(work.decorated_outer_height);
    let outer_width = if decorations { work.decorated_outer_width } else { WIDTH };
    let left = match role {
        SteadyRole::A => work.left,
        SteadyRole::B => i32::try_from(i64::from(work.right) - i64::from(outer_width))
            .map_err(|_| "Initial B position is outside desktop coordinate range")?,
    };

    Ok((IVec2::new(left, work.top), decorations))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::client::steady_projection::{Rect, projection_from_metrics};

    const FIT: MeasuredPrimaryWorkArea = MeasuredPrimaryWorkArea {
        left: -160,
        top: 40,
        right: 2432,
        bottom: 800,
        dpi: 96,
        decorated_outer_width: 1296,
        decorated_outer_height: 758,
    };

    include!("cases/steady_window/decorated_exact_fit_uses_disjoint_initial_positions.rs");

    include!("cases/steady_window/removes_decorations_only_when_stock_frames_do_not_fit.rs");

    include!("cases/steady_window/measures_frame_delta_and_refuses_stale_or_inconsistent_projection.rs");

    include!("cases/steady_window/refuses_ineligible_projection_without_a_window.rs");
}
