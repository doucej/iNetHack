/*
 *  iphone.c
 *  iNetHack
 *
 *  Created by dirk on 6/26/09.
 *  Copyright 2009 Dirk Zimmermann. All rights reserved.
 *
 */

//  This file is part of iNetHack.
//
//  iNetHack is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, version 2 of the License only.
//
//  iNetHack is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with iNetHack.  If not, see <http://www.gnu.org/licenses/>.

#import "winiphone.h"
#import "MainViewController.h"
#import "Window.h"
#import "NethackMenuItem.h"
#import "NethackYnFunction.h"
#import "NethackEvent.h"
#import "NethackEventQueue.h"
#import "NSString+Regexp.h"
#import "TilePosition.h"

#import <UIKit/UIKit.h>
#import <CoreHaptics/CoreHaptics.h>

// for md5 methods
#import "Hearse.h"

#import "NSString+Regexp.h"

#include <stdio.h>
#include <fcntl.h>
#include "dlb.h"
#include "hack.h"

#ifdef __APPLE__
#include "TargetConditionals.h"
#endif

#define kOptionUsername (@"username")
#define kOptionAutopickup (@"autopickup")
#define kOptionPickupTypes (@"pickupTypes")
#define kOptionBoulderSym (@"boulderSym")
#define kOptionTravel (@"travel")
#define kOptionPickupThrown (@"pickupThrown")
#define kOptionWizard (@"wizard")
#define kOptionAutokick (@"autokick")
#define kOptionTime (@"time")
#define kOptionShowExp (@"showexp")
#define kOptionAutoDig (@"autodig")

#undef DEFAULT_WINDOW_SYS
#define DEFAULT_WINDOW_SYS "iphone"

static CHHapticEngine *hapticEngine = nil;
boolean dohaptics = TRUE;

boolean winiphone_autokick = TRUE;
boolean winiphone_clickable_tiles = FALSE;
boolean winiphone_travel = TRUE;

struct window_procs iphone_procs = {
WPID(iphone),	  /* iNethack2 5.0: "iphone", wp_iphone */
WC_COLOR|WC_HILITE_PET|
WC_ASCII_MAP|WC_TILED_MAP|
WC_FONT_MAP|WC_TILE_FILE|WC_TILE_WIDTH|WC_TILE_HEIGHT|
WC_PLAYER_SELECTION|WC_SPLASH_SCREEN,
0L,
{FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE,
 FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE, FALSE}, /* colors */
iphone_init_nhwindows,
iphone_player_selection,
iphone_askname,
iphone_get_nh_event,
iphone_exit_nhwindows,
iphone_suspend_nhwindows,
iphone_resume_nhwindows,
iphone_create_nhwindow,
iphone_clear_nhwindow,
iphone_display_nhwindow,
iphone_destroy_nhwindow,
iphone_curs,
iphone_putstr,
genl_putmixed,
iphone_display_file,
iphone_start_menu,
iphone_add_menu,
iphone_end_menu,
iphone_select_menu,
genl_message_menu,	  /* no need for X-specific handling */
iphone_mark_synch,
iphone_wait_synch,
#ifdef CLIPPING
iphone_cliparound,
#endif
#ifdef POSITIONBAR
donull,
#endif
iphone_print_glyph,
iphone_raw_print,
iphone_raw_print_bold,
iphone_nhgetch,
iphone_nh_poskey,
iphone_nhbell,
iphone_doprev_message,
iphone_yn_function,
iphone_getlin,
iphone_get_ext_cmd,
iphone_number_pad,
iphone_delay_output,
#ifdef CHANGE_COLOR	 /* only a Mac option currently */
donull,
donull,
#endif
iphone_outrip,
genl_preference_update,
genl_getmsghistory,
genl_putmsghistory,
genl_status_init,
genl_status_finish,
genl_status_enablefield,
genl_status_update,
genl_can_suspend_no,
iphone_update_inventory,
iphone_ctrl_nhwindow,
};

// ScreenTimer object to handle updating map for animated tilesets.
@interface ScreenTimer : NSObject
@end

@implementation ScreenTimer

- (void)timerAction {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        while (true) {
            [[MainViewController instance] updateScreen];
            
            if ([[MainViewController instance] animFrame] == 0) {
                [[MainViewController instance] setAnimFrame: 2];
            } else {
                [[MainViewController instance] setAnimFrame: 0];
            }
            usleep(500000); // sleep for 0.5 seconds.
        }
    });
}
@end

@interface WinIPhone : NSObject {}

+ (void) triggerInitialize;

@end

@implementation WinIPhone

+ (void) triggerInitialize {
	// do nothing
}

+ (void) initialize {
	NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
	[defaults registerDefaults:[NSDictionary dictionaryWithObjectsAndKeys:
								@"YES", kOptionAutopickup,
								@"$\"=/!?+", kOptionPickupTypes,
                                @"`", kOptionBoulderSym,
                                @"YES", kOptionTravel,
                                @"YES", kOptionPickupThrown,
								@"YES", kOptionAutokick,
								@"YES", kOptionShowExp,
								@"YES", kOptionTime,
								@"YES", kOptionAutoDig,
								nil]];
}

@end

FILE *iphone_fopen(const char *filename, const char *mode) {
	NSString *path = [[NSBundle mainBundle]
					  pathForResource:[NSString stringWithCString:filename encoding:NSASCIIStringEncoding] ofType:@""];
	const char *pathc = [path fileSystemRepresentation];
	FILE *file = fopen(pathc, mode);
	return file;
}

// These must be defined but are not used (they handle keyboard interrupts).
void intron() {}
void introff() {}

int dosuspend() {
	//NSLog(@"dosuspend");
	return 0;
}

int dosh() {
	//NSLog(@"dosh");
	return 0;
}

void error(const char *s, ...) {
	//NSLog(@"error: %s");
	exit(0);
}

void regularize(char *s) {
	register char *lp;

	for (lp = s; *lp; lp++) {
		if (*lp == '.' || *lp == ':')
			*lp = '_';
	}
}

int child(int wt) {
	//NSLog(@"child %d", wt);
	return 0;
}

#pragma mark nethack window system API

void iphone_init_nhwindows(int* argc, char** argv) {
	iflags.window_inited = TRUE;
	/* Keep all end-of-game score output in one NHW_TEXT window.  Without
	   this, topten_print() falls back to raw_print() and the iPhone backend
	   presents every individual score line as a separate OK modal. */
	iflags.toptenwin = TRUE;
	set_option_mod_status("toptenwin", set_in_config);
}

void iphone_player_selection() {
	//strcpy(pl_character, "Barb");
	[[MainViewController instance] doPlayerSelection];
}

void iphone_askname() {
	if (!wizard) {
		NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
		NSString *name = [defaults objectForKey:kOptionUsername];

		if (!name || name.length == 0) {
			name = [NSFullUserName() capitalizedString];
			[defaults setObject:name forKey:kOptionUsername];
		}
		// issue 33 patch provided by ciawal
		if(![name getCString:svp.plname maxLength:PL_NSIZ encoding:NSASCIIStringEncoding]) {
			// If the conversion fails attempt to perform a lossy conversion instead
			NSData* lossyName = [name dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:YES];
			[lossyName getBytes:svp.plname length:PL_NSIZ-1];
			svp.plname[lossyName.length] = 0;
		}
		//NSCAssert1(svp.plname[0], @"Failed to init plname from name '%@'", name);
        if (!svp.plname[0]) {
            strcpy(svp.plname, "Mobile User");
            [defaults setObject:@"Mobile User" forKey:kOptionUsername];
        }
	} else {
		strcpy(svp.plname, "wizard");
	}
}

void iphone_get_nh_event() {
	//NSLog(@"iphone_get_nh_event");
}

void iphone_exit_nhwindows(const char *str) {
	// please don't touch this without previous discussion dirkz
	NSLog(@"iphone_exit_nhwindows %s", str);
}

void iphone_suspend_nhwindows(const char *str) {
	NSLog(@"iphone_suspend_nhwindows %s", str);
}

void iphone_resume_nhwindows() {
	NSLog(@"iphone_resume_nhwindows");
}

winid iphone_create_nhwindow(int type) {
	winid wid = [[MainViewController instance] createWindow:type];
	//NSLog(@"iphone_create_nhwindow(%d) -> %d", type, wid);
	return wid;
}

void iphone_clear_nhwindow(winid wid) {
	//NSLog(@"iphone_clear_nhwindow %d", wid);
	Window *w = [[MainViewController instance] windowWithId:wid];
	[w clear];
}

void iphone_display_nhwindow(winid wid, boolean block) {
	//NSLog(@"iphone_display_nhwindow %d", wid);
	[[MainViewController instance] displayWindowId:wid blocking:block ? YES:NO];
}

void iphone_destroy_nhwindow(winid wid) {
	//NSLog(@"iphone_destroy_nhwindow %d", wid);
	[[MainViewController instance] destroyWindow:wid];
}

void iphone_curs(winid wid, int x, int y) {
	//NSLog(@"iphone_curs %d %d,%d", wid, x, y);
}

void iphone_putstr(winid wid, int attr, const char *text) {
	//NSLog(@"iphone_putstr %d %s", wid, text);
	Window *w = [[MainViewController instance] windowWithId:wid];
	[w putString:text];
}

void iphone_display_file(const char *filename, boolean must_exist) {
	//NSLog(@"iphone_display_file %s", filename);
	[[MainViewController instance] displayFile:[NSString stringWithCString:filename encoding:NSASCIIStringEncoding]
									 mustExist:must_exist ? YES : NO];
}

void iphone_start_menu(winid wid, unsigned long behavior) {
	//NSLog(@"iphone_start_menu %d", wid);
	Window *w = [[MainViewController instance] windowWithId:wid];
	[w startMenu];
}

void iphone_add_menu(winid wid, const glyph_info *glyphinfo,
					 const ANY_P *identifier,
					 char accelerator, char group_accel, int attr,
					 int color, const char *str, unsigned int itemflags) {
	//NSLog(@"iphone_add_menu %d %s", wid, str);
	int glyph = glyphinfo ? glyphinfo->glyph : 0;
	BOOL presel = (itemflags & MENU_ITEMFLAGS_SELECTED) ? YES : NO;
    NethackMenuItem *i = [[NethackMenuItem alloc] initWithId:identifier title:str glyph:glyph preselected:presel accelerator:accelerator];
	Window *w = [[MainViewController instance] windowWithId:wid];
	[w addMenuItem:i];
	[i release];
}

void iphone_end_menu(winid wid, const char *prompt) {
	//NSLog(@"iphone_end_menu %d, %s", wid, prompt);
	if (prompt) {
		Window *w = [[MainViewController instance] windowWithId:wid];
		w.menuPrompt = [NSString stringWithCString:prompt encoding:NSASCIIStringEncoding];
	}
}

int iphone_select_menu(winid wid, int how, menu_item **selected) {
	//NSLog(@"iphone_select_menu %x", wid);
	Window *w = [[MainViewController instance] windowWithId:wid];
	w.menuHow = how;
	[[MainViewController instance] displayMenuWindow:w];
	*selected = w.menuList;
	//NSLog(@"iphone_select_menu -> %d", w.menuResult);
	w.menuPrompt = nil;
	return w.menuResult;
}

void iphone_update_inventory(int winid) {
	//NSLog(@"iphone_update_inventory");
}

win_request_info *iphone_ctrl_nhwindow(winid wid, int req, win_request_info *info) {
	//NSLog(@"iphone_ctrl_nhwindow %d %d", wid, req);
	return NULL;
}

void iphone_mark_synch() {
	//NSLog(@"iphone_mark_synch");
}

void iphone_wait_synch() {
	//NSLog(@"iphone_wait_synch");
}

void iphone_cliparound(int x, int y) {
	//NSLog(@"iphone_cliparound %d,%d", x, y);
	MainViewController *v = [MainViewController instance];
	v.clip.x = x;
	v.clip.y = y;
}
void iphone_print_glyph(winid wid, coordxy x, coordxy y,
						const glyph_info *glyphinfo,
						const glyph_info *bkglyphinfo) {
	//NSLog(@"iphone_print_glyph %d %d,%d", wid, x, y);
	Window *w = [[MainViewController instance] windowWithId:wid];
	[w setGlyph:(glyphinfo ? glyphinfo->glyph : 0) atX:x y:y];
}

void iphone_raw_print(const char *str) {
	if (strlen(str)) {
		NSLog(@"raw_print %s", str);
		winid window = create_nhwindow(NHW_TEXT);
		putstr(window, ATR_NONE, str);
		display_nhwindow(window, true);
		destroy_nhwindow(window);
	}
}

void iphone_raw_print_bold(const char *str) {
	if (strlen(str)) {
		NSLog(@"raw_print_bold %s", str);
		winid window = create_nhwindow(NHW_TEXT);
		putstr(window, ATR_BOLD, str);
		display_nhwindow(window, true);
		destroy_nhwindow(window);
	}
}

int iphone_nhgetch() {
	NSLog(@"iphone_nhgetch");
	return 0;
}

int iphone_nh_poskey(coordxy *x, coordxy *y, int *mod) {
	//NSLog(@"iphone_nh_poskey");
	NethackEvent *e = [[[MainViewController instance] nethackEventQueue] waitForNextEvent];
	*x = e.x;
	*y = e.y;
	*mod = CLICK_1;
	return e.key;
}

void iphone_nhbell() {}

// message log is accessible from the menu, so we don't really need it here
int iphone_doprev_message() {
	//NSLog(@"iphone_doprev_message");
	return 0;
}

// expands stuff like 'a-c' into 'abc'
static NSString *expandInventoryLetters(NSString *lets) {
	NSMutableString *res = [NSMutableString string];
	char lastChar;
	BOOL isRange = NO;
	for (int i = 0; i < lets.length; ++i) {
		char c = [lets characterAtIndex:i];
		if (isRange) {
			for (char ch = lastChar+1; ch <= c; ++ch) {
				[res appendString:[NSString stringWithFormat:@"%c", ch]];
			}
			isRange = NO;
		} else if (c == '-' && lastChar) {
			isRange = YES;
		} else {
			[res appendString:[NSString stringWithFormat:@"%c", c]];
			lastChar = c;
		}
	}
	//NSLog(@"expandInventoryLetters(@%) -> %@", lets, res);
	return res;
}

char iphone_yn_function(const char *question, const char *choices, char def) {
	NSLog(@"iphone_yn_function %s", question);
	[[MainViewController instance] updateScreen];
	if (!choices) {
		NSString *s = [NSString stringWithCString:question encoding:NSASCIIStringEncoding];
		if ([s containsString:@"direction"]) {
			return [[MainViewController instance] getDirectionInput];
		} else {
			NSString *q = [NSString stringWithCString:question encoding:NSASCIIStringEncoding];
			NSString *preLets = [q substringBetweenDelimiters:@"[]"];
			if (preLets && preLets.length > 0) {
				Window *inventoryWindow = [[MainViewController instance] windowWithId:WIN_INVEN];
				inventoryWindow.nethackMenuItem = nil;
				BOOL alphaBegan = NO;
				BOOL terminateLoop = NO;
				int index;
				int start=0; //iNethack2: initializing this as it was causing a crash when bringing up screens with no inventory options
				for (int i = 0; i < preLets.length && !terminateLoop; ++i) {
					index = i;
					char c = [preLets characterAtIndex:i];
					if (!alphaBegan) {
						switch (c) {
							case '$':
								inventoryWindow.acceptMoney = YES;
								break;
							case '-':
								inventoryWindow.acceptBareHanded = YES;
								break;
							default:
								if (isalpha(c)) {
									start = i;
									alphaBegan = YES;
								}
								break;
						}
					} else {
						if (c == ' ') {
							terminateLoop = YES;
						}
					}
				}
				if (!terminateLoop) {
					index++;
				}
				NSRange r = NSMakeRange(start, index-start);
				NSString *lets = [preLets substringWithRange:r];
				r = [preLets rangeOfString:@"or "];
                if (r.location == NSNotFound) {
                    r = [preLets rangeOfString:@"*"]; // If you don't have the appopriate item we still need the * option to be visible.
                }
				if (r.location != NSNotFound) {
					NSString *moreOptions = [preLets substringFromIndex:r.location+r.length];
                    if ([preLets  isEqual: @"*"]) {
                        moreOptions = preLets;
                    }
					for (int i = 0; i < moreOptions.length; ++i) {
						char c = [moreOptions characterAtIndex:i];
						if (c == '*') {
							inventoryWindow.acceptMore = YES;
						}
					}
				}
				lets = expandInventoryLetters(lets);
				inventoryWindow.menuPrompt = q;
				char c = display_inventory([lets cStringUsingEncoding:NSASCIIStringEncoding], TRUE);
				inventoryWindow.acceptMoney      = NO;
				inventoryWindow.acceptBareHanded = NO;
				inventoryWindow.acceptMore       = NO;
				if (inventoryWindow.nethackMenuItem && inventoryWindow.nethackMenuItem.amount != -1) {
					int amount = inventoryWindow.nethackMenuItem.amount;
					inventoryWindow.nethackMenuItem = nil;
					NSString *stringAmount = [NSString stringWithFormat:@"%d%c", amount, c];
					c = [stringAmount characterAtIndex:0];
					for (int i = 1; i < stringAmount.length; ++i) {
						char ch = [stringAmount characterAtIndex:i];
						[[[MainViewController instance] nethackEventQueue] addKeyEvent:ch];
					}
					return c;
				} else {
					return c;
				}
			} else {
				// no preLets defined ([])
				iphone_putstr(WIN_MESSAGE, ATR_NONE, question);
				[[MainViewController instance] updateScreen];
				[[MainViewController instance] showKeyboard:YES];
				NethackEvent *e = [[[MainViewController instance] nethackEventQueue] waitForNextEvent];
				[[MainViewController instance] showKeyboard:NO];
				return e.key;
			}
		}
	} else {
		NSString *s = [NSString stringWithCString:question encoding:NSASCIIStringEncoding];
		if ([s isEqualToString:@"Really save?"] || [s isEqualToString:@"Overwrite the old file?"]) {
			return 'y';
		} 
		NethackYnFunction *yn = [[NethackYnFunction alloc] initWithQuestion:question choices:choices defaultChoice:def];
		[[MainViewController instance] displayYnQuestion:yn];
		[yn autorelease];
		return yn.choice;
	}
}

void iphone_getlin(const char *prompt, char *line) {
	//NSLog(@"iphone_getlin %s", prompt);
	[[MainViewController instance] getLine:line prompt:prompt];
}

int iphone_get_ext_cmd() {
	return [[MainViewController instance] getExtendedCommand];
}

void iphone_number_pad(int num) {
	//NSLog(@"iphone_number_pad %d", num);
}

void iphone_delay_output() {
	//NSLog(@"iphone_delay_output");
    usleep(50000); // Standard delay so animations are visible.
}

void iphone_outrip(winid wid, int how, time_t when) {
	//NSLog(@"iphone_outrip %d", wid);
}

#pragma mark options

void iphone_init_options() {
    [WinIPhone triggerInitialize];
    iflags.use_color = TRUE;
    flags.runmode = RUN_STEP;
    flags.verbose = TRUE;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    //iNethack2: custom boulder symbol
    NSString *boulderSym = [defaults objectForKey:kOptionBoulderSym];
    if (boulderSym==NULL)
        boulderSym=@"`";
    const char *bould = [boulderSym UTF8String];
    boulderSym = [boulderSym substringToIndex:1];
    //Update user preference to ensure it's only 1 character long
    if ([[NSUserDefaults standardUserDefaults] stringForKey:@"boulderSym"]) {
        [[NSUserDefaults standardUserDefaults] setObject:boulderSym forKey:@"boulderSym"];
    }
    iflags.bouldersym = (uchar) bould[0];
    
    // Nethack 36: custom boulders work different now.
    if (![boulderSym isEqual: @"`"]) {
        go.ov_primary_syms[SYM_BOULDER + SYM_OFF_X] = (nhsym) iflags.bouldersym;
        go.ov_rogue_syms[SYM_BOULDER + SYM_OFF_X] = (nhsym) iflags.bouldersym;
        init_primary_symbols();
        init_showsyms();
    }

    //iNethack2: pickup_thrown setting
    flags.pickup_thrown = [defaults boolForKey:kOptionPickupThrown];
    
    flags.pickup = [defaults boolForKey:kOptionAutopickup];
    NSString *pickupTypes = [defaults objectForKey:kOptionPickupTypes];
    if (flags.pickup && pickupTypes) {
        NSMutableString *tmp = [NSMutableString string];
        for (int i = 0; i < pickupTypes.length; ++i) {
            int oc_sym = def_char_to_objclass([pickupTypes characterAtIndex:i]);
            if (![tmp containsChar:oc_sym]) {
                [tmp appendFormat:@"%c", oc_sym];
            }
        }
        [tmp getCString:flags.pickup_types maxLength:MAXOCLASSES encoding:NSASCIIStringEncoding];
    }

#if TARGET_IPHONE_SIMULATOR
    wizard = YES; //iNethack2 YES for sim usually..
#else
    wizard = [defaults boolForKey:kOptionWizard];
#endif

    winiphone_autokick = [defaults boolForKey:kOptionAutokick];
    //iNethack2: travel setting. not the travelcmd setting as that would prevent clickable tiles from working.
    winiphone_travel = [defaults boolForKey:kOptionTravel];
    flags.showexp = [defaults boolForKey:kOptionShowExp];
    flags.time = [defaults boolForKey:kOptionTime];
    flags.autodig = [defaults boolForKey:kOptionAutoDig];
    flags.lit_corridor = true;
    NSLog(@"Wizard is %d", wizard);
}

void iphone_override_options() {
	// somehow the flags seem to be erased (after restore?)
	// so just call it again
	iphone_init_options();
}

void process_options(int argc, char *argv[]) {
}

#pragma mark main

void iphone_remove_stale_files() {
	NSString *pattern = [NSString stringWithFormat:@"%d%s", getuid(),
						 [NSUserName() cStringUsingEncoding:NSASCIIStringEncoding]];

    NSArray *filelist= [[NSFileManager defaultManager] contentsOfDirectoryAtPath:@"." error:nil];
    
	for (NSString *filename in filelist) {
		if ([filename startsWithString:pattern]) {
			int fail = unlink([filename fileSystemRepresentation]);
			if (!fail) {
				NSLog(@"removed %@", filename);
			} else {
				NSLog(@"failure to remove %@", filename);
			}
		}
	}
}

void
getlock(void)
{
	int fd;
	int pid = getpid(); /* Process ID */

	set_levelfile_name(gl.lock, 0);

	const char* fq_lock = fqname(gl.lock, LEVELPREFIX, 1);
	if ((fd = open(gl.lock, O_RDWR | O_EXCL | O_CREAT, 0644)) == -1) {
        //char c = yn("There are files from a game in progress. Recover?");
        char c = 'y'; // 2.1.0+: autoload checkpoint file to work smoothly with new saving method.
		if (c != 'y' && c != 'Y') {
			int fail = unlink(gl.lock);
			if (!fail) {
				iphone_remove_stale_files();
				fd = open(gl.lock, O_RDWR | O_EXCL | O_CREAT, 0644);
				delete_savefile();
			} else {
				panic("Failed to unlink %s", gl.lock);
			}
		} else {
			// Try to recover
			if(!recover_savefile()) {
// iNethack36: let's just silently ignore it.
//				int fail = unlink(lock);
//				NSCAssert1(!fail, @"Failed to unlink lock %s", lock);
//				panic("Couldn't recover old game.");
                iphone_remove_stale_files();
                fd = open(gl.lock, O_RDWR | O_EXCL | O_CREAT, 0644);
                delete_savefile();
			} else {
				set_levelfile_name(gl.lock, 0);
				fd = open(fq_lock, O_RDWR | O_EXCL | O_CREAT, 0644);
			}
		}
	}
	
	if (write(fd, (char *)&pid, sizeof (pid)) != sizeof (pid))  {
		raw_printf("Could not lock the game %s.", gl.lock);
		panic("Disk locked?");
	}
	close (fd);
}

void iphone_test_main() {
	// place for threaded tests
}

void iphone_test_endianness() {
	NSString *filename = @"endianness";
	const char *cFilename = [filename fileSystemRepresentation];
	int someInt = 42;
	[[NSFileManager defaultManager] removeItemAtPath:filename error:NULL];
	int fd = open(cFilename, O_CREAT | O_WRONLY, S_IRUSR | S_IWUSR);
	write(fd, &someInt, sizeof(someInt));
	close(fd);
	NSLog(@"wrote %d", someInt);

	char buffer[4];
	fd = open(cFilename, O_RDONLY);
	read(fd, buffer, sizeof(buffer));
	close(fd);
	NSLog(@"read %d %d %d %d", buffer[0], buffer[1], buffer[2], buffer[3]);
	[[NSFileManager defaultManager] removeItemAtPath:filename error:NULL];
}

void iphone_will_load_bones(const char *bonesid) {
	//NSLog(@"load bones %s", bonesid);
	NSString *src = [NSString stringWithFormat:@"./bon%s", bonesid]; //iNethack2 prepending with ./
	NSString *dest = [NSString stringWithFormat:@"./bon%s.bad", bonesid]; //iNethack2 prepending with ./
	NSString *md5 = [Hearse md5HexForFile:src];
	NSError *error = nil;
	[md5 writeToFile:dest atomically:YES encoding:NSASCIIStringEncoding error:&error];
}

void iphone_finished_bones(const char *bonesid) {
	//NSLog(@"finished bones %s", bonesid);
	NSString *dest = [NSString stringWithFormat:@"bon%s.bad", bonesid];
	NSError *error = nil;
	[[NSFileManager defaultManager] removeItemAtPath:dest error:&error];
}
//iNethack2: pass along the glyph cache reset
void iphone_reset_glyph_cache(void) {
	[[MainViewController instance] resetGlyphCache];
}

// Reset haptic engine so it is recreated next time.
void iphone_haptic_reset() {
    hapticEngine = nil;
}

// Trigger haptic feedback when damaged.
void iphone_haptic(int haptictype) {
    dohaptics = [[NSUserDefaults standardUserDefaults] floatForKey:@"haptics"];
    if ([[NSUserDefaults standardUserDefaults] objectForKey:@"haptics"] == nil) {
        // Possible they haven't updated settings since this option was added. Default is true.
        [[NSUserDefaults standardUserDefaults] setBool:TRUE forKey:@"haptics"];
        [[NSUserDefaults standardUserDefaults] synchronize];
        dohaptics = TRUE;
    }
    if (!dohaptics) {
        return;
    }

    if (@available(iOS 13.0, *)) { // Core Haptics requires iOS 13 or later
        if (!hapticEngine) {  // Create the engine only once
            // Check if the device supports haptics
            if (!CHHapticEngine.capabilitiesForHardware.supportsHaptics) {
                NSLog(@"Haptics not supported on this device");
                dohaptics = FALSE;
                return;
            }

            NSError *error = nil;
            
            hapticEngine = [[CHHapticEngine alloc] initAndReturnError:&error];
            if (!hapticEngine) {
                NSLog(@"Failed to create haptic engine: %@", error);
                dohaptics = FALSE;
                return; // Early return if engine creation fails
            }
            [hapticEngine startAndReturnError:&error];
            if (error) {
                NSLog(@"Failed to start haptic engine: %@", error);
                dohaptics = FALSE;
                hapticEngine = nil; // Reset if start fails. Important!
                return;
            }
        }

        NSError *error = nil;
        CHHapticEvent *event = nil;
        CHHapticEventParameter *intensity;
        CHHapticEventParameter *sharpness;
        if (haptictype == HAPTIC_VIBRATING) {
            intensity = [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticIntensity value:1.0];
            sharpness = [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticSharpness value:0.2];
            event = [[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticContinuous parameters:@[intensity, sharpness] relativeTime:0.0 duration:0.6];
        } else {
            intensity = [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticIntensity value:1.0];
            sharpness = [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticSharpness value:0.5];
            event = [[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticContinuous parameters:@[intensity, sharpness] relativeTime:0.0 duration:0.2];
        }
        CHHapticPattern *pattern = [[CHHapticPattern alloc] initWithEvents:@[event] parameterCurves:@[] error:&error];
                if (pattern) {
                    id<CHHapticPatternPlayer> player = [hapticEngine createPlayerWithPattern:pattern error:&error];
                    if (error) {
                        NSLog(@"Error creating haptic player: %@", error.localizedDescription);
                        return;
                    }
                    // Start the player
                    [player startAtTime:0 error:&error];
                    if (error) {
                        NSLog(@"Error starting haptic player: %@", error.localizedDescription);
                    }
                } else {
                    NSLog(@"Failed to create haptic pattern: %@", error);
                }
    } else {
        // Use simple method.
        UINotificationFeedbackGenerator *generator = [[UINotificationFeedbackGenerator alloc] init];
        [generator notificationOccurred:UINotificationFeedbackTypeSuccess];
    }
}

// iNethack2 5.0: the old dlb 64-bit version helpers
// (check_version_64/uptodate_64/store_version_64) are gone; 5.0
// handles save/bones versioning in the core (see files.c).

// iNetack added function copied from sys/unix/unixmain.c
unsigned long
sys_random_seed()
{
    unsigned long seed = 0L;
    unsigned long pid = (unsigned long) getpid();
    boolean no_seed = TRUE;
#ifdef DEV_RANDOM
    FILE *fptr;

    fptr = fopen(DEV_RANDOM, "r");
    if (fptr) {
        fread(&seed, sizeof (long), 1, fptr);
        has_strong_rngseed = TRUE;  /* decl.c */
        no_seed = FALSE;
        (void) fclose(fptr);
    } else {
        /* leaves clue, doesn't exit */
        paniclog("sys_random_seed", "falling back to weak seed");
    }
#endif
    if (no_seed) {
        seed = (unsigned long) getnow(); /* time((TIME_type) 0) */
        /* Quick dirty band-aid to prevent PRNG prediction */
        if (pid) {
            if (!(pid & 3L))
                pid -= 1L;
            seed *= pid;
        }
    }
    return seed;
}



void iphone_main() {
	int argc = 0;
	char **argv = NULL;

    ScreenTimer *screenTimer = [[ScreenTimer alloc] init];
    [screenTimer timerAction];

	/* iNethack2 5.0: follow sys/unix/unixmain.c main() flow.
	   x_maze_max/y_maze_max are now initialized via the gx grid
	   (decl.c); set_wear(0)/pickup(1) happen in moveloop_preamble(). */

	/* early_init() must run before initoptions(): it initializes the
	   obj_descr[], monster and decl global tables that initoptions()
	   reads (e.g. fill_glyphid_cache() -> parse_id() dereferences
	   obj_descr[].oc_name/oc_descr). Mirrors unixmain.c main().
	   NB: early_init()->crashreport_init() does `char *binfile = argv[0]`
	   on MACOS, so argv must not be NULL — supply a stub. */
	{
		char *early_argv[] = { (char *) "iNetHack2", NULL };
		early_init(1, early_argv);
	}

	svh.hackpid = getpid();
	u.uhp = 1; /* prevent RIP on early quits */

	choose_windows(DEFAULT_WINDOW_SYS); /* choose a default window system */
	initoptions();			   /* read the resource file */
	init_nhwindows(&argc, argv);	   /* initialize the window system */
	iphone_init_options();

    NSString* logFilePath =	[[NSString alloc] initWithCString:LOGFILE encoding:NSASCIIStringEncoding];

    logFilePath = [NSString stringWithFormat:@"./%@", logFilePath]; //iNethack2 -- fix for iOS8.. needs full path

    if (![[NSFileManager defaultManager] fileExistsAtPath:logFilePath]) {
		[[NSFileManager defaultManager] createFileAtPath:logFilePath contents:nil attributes:nil];
	}
	[logFilePath release];

	check_recordfile("");

	dlb_init();
	vision_init();
	init_sound_disp_gamewindows();   /* create & display the game windows */

	/* wizard mode access is deferred until here */
	set_playmode();
	gp.plnamelen = 0; /* plname always comes from iphone_askname() */
	plnamesuffix();   /* calls askname() if plname[] is empty */

	Sprintf(gl.lock, "%d%s", getuid(), [NSUserName() cStringUsingEncoding:NSASCIIStringEncoding]);
	if (*svp.plname)
		getlock();

	NHFILE *nhfp;
    boolean restored = FALSE;
	if (*svp.plname && (nhfp = restore_saved_game()) != 0) {
#ifdef WIZARD
		/* Since wizard is actually flags.debug, restoring might
		 * overwrite it.
		 */
		boolean remember_wiz_mode = wizard;
#endif
		//(void) chmod(fq_save,0);	/* disallow parallel restores */
		(void) signal(SIGINT, (SIG_RET_TYPE) done1);
#ifdef NEWS
		if(iflags.news) {
		    display_file(NEWS, FALSE);
		    iflags.news = FALSE; /* in case dorecover() fails */
		}
#endif
		pline("Restoring save file...");
		mark_synch();	/* flush output */
		if (dorecover(nhfp)) {
			restored = TRUE;
			//wd_message();
#ifdef WIZARD
			if(!wizard && remember_wiz_mode) wizard = TRUE;
#endif
			check_special_room(FALSE);

			if (discover || wizard) {
				if(y_n("Do you want to keep the save file?") == 'n') {
				    (void) delete_savefile();
				}
				else {
				    //(void) chmod(fq_save,FCMASK); /* back to readable */
					// compress only works in the sim
					//compress(fq_save);
				}
			}
		}
		if (program_state.in_self_recover) {
			program_state.in_self_recover = FALSE;
		}
	}

	if (!restored) {
		player_selection();
		newgame();
		//wd_message();
	}

	iphone_override_options();
	[[MainViewController instance] setGameInProgress:YES];
	moveloop(restored);
	[[MainViewController instance] setGameInProgress:NO];
	exit(EXIT_SUCCESS);
}
