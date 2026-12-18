# Design plan: the shape he is judging

He said the sources and the reliability are already better than the competitors
and the shape is not. That is the brief. This is the plan, screen by screen,
before anything is rebuilt. Every screen names the art it carries, the one
thing that moves on it, and what that movement costs.

Two rules sit above every screen:

- **Art earns its place.** Code-drawn or generated, one style, one palette, no
  text inside a picture. If a screen has nothing true to draw, it gets no art
  rather than decoration.
- **Movement is transform and opacity only.** Nothing that repaints a canvas
  every frame, nothing while the app is backgrounded, nothing under
  reduce-motion. If a screen drops frames with the art moving, the art stops
  moving on that screen rather than the frame rate dropping.

## What is wrong with the shape today

The app is a stack of cards: every screen is a header, then rounded boxes with
a title and a row of facts. It reads as a form. Nothing on the screen tells you
what the app is for at a glance, and nothing has a focal point, so the eye has
nowhere to land. The one exception, the road hero on home, is the right idea
and is the smallest thing on the screen.

## The screens

### 1. Home, a trip running or not

**Today:** pills, a road hero with the year's money, one button, a card of two
figures, a week bar chart, then recent trips.

**Art:** the road hero becomes the screen. It runs edge to edge from under the
header to the start button, and the marker sits at the year's progress, so the
distance driven this year is a position on a road rather than a number in a
caption. The year's claimable figure sits on the road in the display type, the
caption moves under it. Generated image: none. This is code-drawn because it
carries the user's own numbers.

**Movement:** the marker travels to a new position when the year's distance
changes (one translate, one widget). While a trip runs, the marker breathes
instead of travelling, and the clock counts. The week bars grow once on first
paint.

**Cost:** one transform on one circle, plus the clock's one-second text
rebuild. The hero canvas itself is painted once and cached by the painter's
`shouldRepaint`.

### 2. The trip list

**Today:** day headers, then a card per day holding rows of time, purpose pill,
distance, client, vehicle.

**Art:** a small drawn road glyph per day, sized to the day's distance, at the
left of each day header: the shape of the week is visible while scrolling
without reading a number. No images.

**Movement:** rows fade and rise as they arrive (already built). The day glyph
draws once.

**Cost:** entrance animations only; nothing loops.

### 3. Rates and sources

**Today:** six country cards, each a title, a rate, a band strip, then a sources
screen of links.

**Art:** each country card gets its authority's document as a drawn artefact: a
small stamped page with the rate and the effective dates on it, in the country's
own colour accent, so a card looks like a citation rather than a fact box. The
bands stay, and become the card's spine rather than a strip inside it.

**Movement:** the bands draw in when the screen opens (already built). The
stamp does not move: a document does not animate.

**Cost:** one draw-in per band, then static.

### 4. Reports

**Today:** two date buttons, a client dropdown, two export buttons, a note.

**Art:** a drawn page that shows the report it will produce: the columns, a few
rows, the total. It changes shape when the range or client changes, so the
button is not a guess about what comes out.

**Movement:** the page's rows settle once when the range changes (opacity), no
continuous movement.

**Cost:** a small widget tree rebuilt on change, no loop.

### 5. Settings

**Today:** five sections of choice rows.

**Art:** one drawn plate at the top: the vehicle, the country, the unit and the
plan, in one glance, because that is the whole configuration of a mileage log.
No image.

**Movement:** none beyond the press response. Settings should be still.

### 6. The three intro pages (built)

Road with a travelling marker, country bands drawing in, phone with the cloud
crossed out. One movement each, both on transform or size.

## What I will do with generated imagery, and what I will not

Generated pictures go where they carry meaning a drawing cannot: the app icon
(done) and the wide feature graphic for the store listing. Inside the app the
art is drawn in code, because every one of these screens shows the user's own
numbers and a picture of somebody else's road would be a lie on a tax record.

## The check before he sees it

- Every screen rendered at 320, 360 and 412 points wide, in all four languages,
  failing on any overflow (already in `test/layout_test.dart`).
- Frames looked at, not described.
- Moving art measured: the frame timings recorded on a real device build before
  the plan is called done, and any screen that drops frames loses the movement.
