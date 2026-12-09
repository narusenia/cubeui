# motion

Balls bouncing across a stage. Each ball is a layer, a clip on a timeline, and shows while its clip does; all of them bounce along the same two curves, x and height, from the start of their clip. Edit the curves in the curve editor beside the stage, and move, trim or mute the clips on the timeline, while the motion plays or is paused. The inspector at the right shows the selected layer: buttons that add or delete a key of its curves at the current time, a color picker for its ball, and a gradient editor for the stage's backdrop. An audio track of thuds, drawn as a waveform, moves the level meter beside the stage.

```sh
c3ro run -p motion   # from the repository root
```
