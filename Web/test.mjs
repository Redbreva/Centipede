// What the shared browser test (BBCGameKit/Web/test.mjs) needs to know about this game.
export default {
  // How far the player must have moved, in the game's units.
  stepRight: 60, mouseRight: 200, stickRight: 100,
  // Before the player is left to their fate, so that the game asks for initials.
  goodScore: 'webGame.game.test_set(0, 30000); webGame.game.test_set(1, 1)',
  // Every frame of the forty minutes: more lives, later waves, and all the creatures out at once.
  keepGoing: `if (g.test_state(4) === 1) {
    if (i % 1500 === 0) g.test_set(1, 5);
    if (i % 1500 === 700) g.test_set(3, 0);
    if (i % 9000 === 8000) g.test_set(2, g.test_state(2) + 3);
  }`,
};
