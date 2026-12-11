# Quatrefoiled rules

Four glaziers, four windows. Glass falls into your window; rows you complete
shatter and fly to your rivals as cullet, the broken glass that fills their
windows from below. The last window standing wins the round.

## Glass

- Pieces are the seven tetrominoes. Every glazier draws the same shapes in
  the same order in a round, so nobody gets better pieces.
- Each piece is one kind of glass: the colour of one of your three rivals, or
  clear. You never draw your own colour.
- Two pieces are on your table: one in play, one waiting. You may swap them
  at any time, as often as you like. The piece you put back is the next one
  to fall, and a new piece joins the table.

## Shattering

- A full row shatters. Its power depends on how many rows went at once:

  | Rows | 1 | 2 | 3 | 4 |
  | --- | --- | --- | --- | --- |
  | Power | 1 | 2 | 3 | 6 |

- Chain: every consecutive drop that shatters adds 1, up to 5.
- Spotless: if the window is empty after the shatter, add 3.
- Your power first breaks cullet that is waiting in your own tray, oldest
  first. A single row's own point never flies: it can only break one waiting
  row. A single in a chain still sends what the chain adds.
- What is left flies to the window whose colour the piece was. Clear glass
  splits between all living rivals as evenly as it can; any remainder goes
  to the tallest stacks.

## Cullet

- Cullet waits in the tray beside a window for 1.2 seconds, shown as slivers
  in the attacker's colour that brighten when they are about to land.
- It rises from the bottom when your piece sets, at most 8 rows per piece.
  Rows that do not fit wait for the next piece.
- Each landing has one gap, in the same column for all its rows.
- A window that takes a rival's cullet is foiled: FOILED and the name of the
  rival who sent most of it show across the window for a moment, larger and
  longer the more rows landed. The tide foils nobody.
- A window shatters when it has no room for a new piece, or when a piece
  sets entirely above it. One that shatters just after a rival's cullet
  landed keeps FOILED on screen next to its placing; one that tops out on
  its own has nobody to blame.

## The tide

- Pieces fall faster as the round goes on.
- The tide comes in at 1:06. One row of cullet rises in every window, then
  another after 6 seconds, and each wait is 15% shorter than the last, down
  to 0.75 seconds. Tide rows rise at once and cannot be broken in the tray.

## Rounds and matches

- The last window standing wins the round. Placements score 4, 3, 2, 1.
- The match goes to the first glazier to reach 5, 10 or 15 points.
- When a window shatters, its colour leaves the game: glass of that colour
  still on tables or in play is re-cut in the colour of a living rival.

## Piece handling

| | |
| --- | --- |
| Move | tap; hold 0.15 s, then repeat 30 times a second |
| Soft drop | 20 rows a second |
| Hard drop | sets the piece at once |
| Lock delay | 0.5 s on the ground, refreshed by moves and turns, 15 times per row |
| Turns | clockwise and counter-clockwise, with wall kicks |

## Bots

Bots fill the windows without a player.

| | Easy | Normal | Hard |
| --- | --- | --- | --- |
| Pause before acting | 0.47 s | 0.2 s | 0.05 s |
| Pause between presses | 0.15 s | 0.08 s | 0.05 s |
| Careless placements | 30% | 8% | none |
| Looks at the other table piece | never | 60% | always |
| Prefers the tallest rival's colour | never | partly | fully |
