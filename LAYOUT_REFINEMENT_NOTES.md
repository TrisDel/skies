# Layout refinement

Changes in this revision:
- Increased the weather header height and safe top inset to prevent the city title,
  current weather summary, and hourly forecast card from crowding one another.
- Kept the city title visible while weather data is loading.
- Reduced oversized temperature typography slightly to give the header a more
  balanced hierarchy.
- Added top and bottom insets to the hourly forecast list so it sits below the
  card title and remains vertically centered.
- Made hourly forecast columns equal-width and centered.
- Reworked the detail row into three equal-width tiles.
- Made the existing detail-tile icon property visible and aligned icon, label,
  and value consistently.
- Refined GlassCard heading contrast and positioning.

Validation:
- Static QML delimiter and project regression tests are included.
- Layout regression tests verify the intended dimensions and spacing bindings.
- These checks do not render Qt Quick. Final visual verification requires the
  target Ubuntu Touch device; please capture a screenshot for pixel-level review.
