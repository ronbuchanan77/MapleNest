# The app is a planning workspace with a custom look

MapleNest is organised as a sidebar workspace (Overview; Your plan; Analysis; Tracking) with a header on every screen holding the Scenario picker, a today's/future dollars toggle and a strip of headline numbers. A large year-by-year stacked bar chart, defaulting to net worth, dominates the Overview; clicking a year opens a Year Detail panel. Alex signed off on this in the v2 prototype (branch `claude/project-thread-2lb51b`), modelled on adviice and WealthAgent rather than a single answer screen.

The look is light and quiet, with colour kept for data, using a custom sidebar and controls instead of default macOS ones. A future reader may wonder why standard `NavigationSplitView` styling and system controls weren't used: it was a deliberate choice for a calmer, data-first look, at the cost of more UI code.

Update, 2026-12-27: the Scenario picker and Scenarios screen were removed to keep the first version simple. Bringing them back is [issue 17](https://github.com/ronbuchanan77/MapleNest/issues/17).
