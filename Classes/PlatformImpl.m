//
//  PlatformImpl.m
//  iNetHack
//
//  Platform glue for NetHack 5.0 on iOS.
//
//  On desktop systems these functions live in sys/unix/unixmain.c, which
//  also contains main().  The iOS app supplies its own main (main.m) and
//  window platform (win/iphone/winiphone.m), so the handful of platform
//  hooks the 5.0 core expects are implemented here instead.
//

#include "hack.h"

/* Change the playground directory.  The app normally chdirs to its
   Documents/nethack sandbox before launching the game (see
   iNethackAppDelegate), so `dir' is usually NULL or already current. */
void
chdirx(const char *dir, boolean wr)
{
    nhUse(wr);
    if (dir && *dir && chdir(dir) < 0) {
        perror(dir);
        error("Cannot chdir to %s.", dir);
        /*NOTREACHED*/
    }
}

/* Returns True iff plname[] was set from a username containing a hyphen.
   iOS has no multi-user login names to consult. */
boolean
whoami(void)
{
    return FALSE;
}

/* Per-install unique id used for save/bone file naming.  Only active when
   NHUUID is defined (it is not in the iOS config), so no-ops. */
void
get_nhuuid(void)
{
}

void
free_nhuuid(void)
{
}

/* Validate explore mode access.  Single-player app with no sysconf user
   lists; always allow (matches the non-SYSCF behavior). */
boolean
authorize_explore_mode(void)
{
    return TRUE;
}