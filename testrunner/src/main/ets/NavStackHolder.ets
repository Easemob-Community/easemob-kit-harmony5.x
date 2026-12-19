/**
 * NavStackHolder — module-level NavPathStack singleton shared between the
 * testrunner index page (which passes it to Navigation) and the test suite
 * (which passes it to HarmonyNavAdapter for T2/T3 real-UI tests).
 *
 * The NavPathStack is created at module-load time so the test suite can
 * import it without depending on page lifecycle timing.
 */
export const sharedNavStack: NavPathStack = new NavPathStack();
