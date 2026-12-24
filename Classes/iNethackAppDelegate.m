//
//  iNethackAppDelegate.m
//  iNetHack
//
//  Created by dirk on 6/16/09.
//  Copyright Dirk Zimmermann 2009. All rights reserved.
//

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

#import "iNethackAppDelegate.h"
#import "MainViewController.h"
#import "NethackEventQueue.h"
#import "MainView.h"
#import "MainMenuViewController.h"
#import "Hearse.h"
#import "FileLogger.h"

#define kBonesFilename (@"filename")
#define kBonesMd5 (@"md5")

@implementation iNethackAppDelegate {
	// Guard so the launch setup runs exactly once, whether UIKit delivers
	// applicationDidFinishLaunching: itself or the scene delegate has to call
	// it manually (see iNetHackSceneDelegate.m).
	BOOL _hasRunFinishLaunching;
}

@synthesize window;

- (void) loggingTest {
	NSString *tmpFile = [FileLogger tmpFileName];
	NSLog(@"tmpFile %@", tmpFile);
	for (int i = 0; i < 500; ++i) {
		FileLogger *logger = [[FileLogger alloc] initWithFile:tmpFile maxSize:250];
		for (int j = 0; j < 1000; ++j) {
			[logger logString:[NSString stringWithFormat:@"This is some logged line #%04d", j]];
		}
		[logger release];
	}
	[[NSFileManager defaultManager] removeItemAtPath:tmpFile error:NULL];
}

- (void)applicationDidFinishLaunching:(UIApplication *)application {
//	[self loggingTest];
//	return;

	if (_hasRunFinishLaunching) {
		return;
	}
	_hasRunFinishLaunching = YES;

	// Smoke-test breadcrumb (unified logging): confirms the delegate wiring
	// and gives us a marker when searching simctl logs.
	NSLog(@"iNethack2: applicationDidFinishLaunching");

	BOOL badBonesSeen = [self checkNetHackDirectories];
    //iNethack2: UPDATE: iOS9 the below fix actually causese issues. commenting out.
 //   [application setStatusBarOrientation:UIInterfaceOrientationPortrait animated:NO]; // prevent start orientation bug
    [application setStatusBarStyle:UIStatusBarStyleLightContent animated:YES];

    // use mainNavigationController.view to skip main menu

    //iNethack2 commented out below, added line after, to get rid of "Application windows are expected to have a root view controller at the end of application launch" message
    //	[window addSubview:mainNavigationController.view];
    [self.window setRootViewController:mainNavigationController];
    //[window addSubview:mainMenuViewController.view];
    [window makeKeyAndVisible];
    self.window.frame = [UIScreen mainScreen].bounds; //iNethack2
    [application setStatusBarHidden:YES];
	
	if (!badBonesSeen) {
		[self launchNetHack];
		[self launchHearse];
	}
}

- (void) applicationDidEnterBackground:(UIApplication *)application {
    // 2.0.8 and earlier we used to run the routine when app was about to terminate to do a save.
    //    return [self applicationWillTerminate:application];

    // Save the zoom level
    [[NSUserDefaults standardUserDefaults] setFloat:[(MainView *) [[MainViewController instance] view] tileSize].width
                                             forKey:kKeyTileSize];
    [[NSUserDefaults standardUserDefaults] synchronize];

    if ([[MainViewController instance] gameInProgress]) {
        // 2.1.0+, Now use the checkpoint system to create a save any time the app enters the background.
        save_currentstate();
    }
}

- (void) applicationDidBecomeActive:(UIApplication *)application {
    [[MainViewController instance] didBecomeActive];    
}

- (void)applicationWillTerminate:(UIApplication *)application {
	[Hearse stop];

    [[NSUserDefaults standardUserDefaults] setFloat:[(MainView *) [[MainViewController instance] view] tileSize].width
											 forKey:kKeyTileSize];
	[[NSUserDefaults standardUserDefaults] synchronize];

    if ([[MainViewController instance] gameInProgress]) {
		dosave();
	} else {
		// NetHack 5.0 removed the global `lock` variable; lock files are now
		// per-file "<name>_lock" next to the locked file. Clean up any stale
		// locks left behind by a previous abnormal exit.
		NSFileManager *fm = [NSFileManager defaultManager];
		NSArray<NSString *> *dirs = @[@".", @"save"];
		for (NSString *dir in dirs) {
			for (NSString *entry in [fm contentsOfDirectoryAtPath:dir error:NULL] ?: @[]) {
				if ([entry hasSuffix:@"_lock"]) {
					NSString *path = [dir stringByAppendingPathComponent:entry];
					[fm removeItemAtPath:path error:NULL];
				}
			}
		}
	}
}

- (void) launchNetHack {
#ifndef HEARSE_ONLY
	[[MainViewController instance] performSelectorOnMainThread:@selector(launchNetHack)
													withObject:nil waitUntilDone:NO];
#endif
}

- (void) launchHearse {
#if !defined(HEARSE_DISABLE)
	[Hearse start];
#endif
}

- (void) createTestBadBonesFile {
	NSString *bones = @"./bonD0.1"; //iNethack2 -- added "./" to path
	[@"contents of bad bones file" writeToFile:bones atomically:NO encoding:NSASCIIStringEncoding error:NULL];
	NSString *md5Bones = [Hearse md5HexForFile:bones];
	[md5Bones writeToFile:@"./bonD0.1.bad" atomically:NO encoding:NSASCIIStringEncoding error:NULL]; //iNethack2 -- added "./"
}

// Copy the 5.0 runtime dat files bundled as app resources into the sandbox
// working directory. Files are stored flat in the bundle root. The bundled
// copy wins when it is newer, so updated game data ships with app updates;
// user-modified copies (older) are otherwise left alone.
- (void) provisionBundledDataFilesTo:(NSString *)dir {
	NSFileManager *fm = [NSFileManager defaultManager];
	NSArray<NSString *> *datNames = @[
		@"help", @"hh", @"cmdhelp", @"keyhelp", @"history", @"opthelp",
		@"optmenu", @"usagehlp", @"wizhelp", @"license", @"symbols",
		@"tribute", @"data", @"rumors", @"oracles", @"engrave",
		@"epitaph", @"bogusmon", @"options"
	];
	NSMutableArray<NSString *> *toCopy = [datNames mutableCopy];
	// all Lua level/theme scripts (*.lua land flat in the bundle root too)
	for (NSString *resource in [fm contentsOfDirectoryAtPath:[NSBundle mainBundle].resourcePath
													   error:NULL] ?: @[]) {
		if ([resource.pathExtension caseInsensitiveCompare:@"lua"] == NSOrderedSame) {
			[toCopy addObject:resource];
		}
	}

	NSString *bundlePath = [NSBundle mainBundle].resourcePath;
	for (NSString *name in toCopy) {
		NSString *src = [bundlePath stringByAppendingPathComponent:name];
		NSString *dst = [dir stringByAppendingPathComponent:name];
		if (![fm fileExistsAtPath:src])
			continue;
		NSTimeInterval srcMod = [[fm attributesOfItemAtPath:src error:NULL]
								 fileModificationDate].timeIntervalSince1970;
		NSTimeInterval dstMod = -1;
		NSDictionary *dstAttrs = [fm attributesOfItemAtPath:dst error:NULL];
		if (dstAttrs)
			dstMod = [dstAttrs fileModificationDate].timeIntervalSince1970;
		if (dstAttrs && dstMod >= srcMod)
			continue; // sandbox copy is up to date
		[fm removeItemAtPath:dst error:NULL];
		NSError *error = nil;
		if (![fm copyItemAtPath:src toPath:dst error:&error]) {
			NSLog(@"failed to provision dat file %@: %@", name, error);
		}
	}
}

- (BOOL) checkNetHackDirectories {
	BOOL badBonesSeen = NO;
	static NSString *const suffix = @".bad";
	static const int suffixLength = 4;
	badBones = [[NSMutableArray alloc] init];
	NSError *error = nil;
	
	// create save directory
	NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
	NSString *saveDirectory = [paths lastObject];
	saveDirectory = [saveDirectory stringByAppendingPathComponent:@"nethack"];
	NSString *currentDirectory = [NSString stringWithString:saveDirectory];
	saveDirectory = [saveDirectory stringByAppendingPathComponent:@"save"];
	NSLog(@"saveDirectory %@", saveDirectory);
	if (![[NSFileManager defaultManager] fileExistsAtPath:saveDirectory]) {
		BOOL succ = [[NSFileManager defaultManager] createDirectoryAtPath:saveDirectory withIntermediateDirectories:YES
															   attributes:nil error:nil];
		if (!succ) {
			NSLog(@"saveDirectory could not be created!");
		}
	}
	[[NSFileManager defaultManager] changeCurrentDirectoryPath:currentDirectory];

	// NetHack 5.0 loads dungeon themes, quest text and various data tables
	// as plain files (nhcore.lua, dungeon.lua, quest.lua, data, oracles, ...)
	// relative to the current directory. Copy the bundled data files into the
	// sandbox working directory before the game starts.
	[self provisionBundledDataFilesTo:currentDirectory];

    NSArray *filelist= [[NSFileManager defaultManager]  contentsOfDirectoryAtPath:saveDirectory error:nil];
    
	NSLog(@"files in save directory");
	for (NSString *filename in filelist) {
		NSLog(@"file %@", filename);
	}

	// simple test case for UI interaction with bad bones
	//[self createTestBadBonesFile];
	
    filelist= [[NSFileManager defaultManager]  contentsOfDirectoryAtPath:@"." error:nil];
    
	NSLog(@"files in current directory %@", currentDirectory);
	for (NSString *file in filelist) {
		NSLog(@"file %@", file);
		NSRange r = [file rangeOfString:suffix];
		if (r.location != NSNotFound && r.location == file.length-suffixLength) {
			NSString *bones = [file stringByReplacingCharactersInRange:r withString:@""];
			if ([[NSFileManager defaultManager] fileExistsAtPath:bones]) {
				NSString *md5Bad = [NSString stringWithContentsOfFile:file encoding:NSASCIIStringEncoding error:NULL];
				NSString *md5Bones = [Hearse md5HexForFile:bones];
				if ([md5Bad isEqual:md5Bones]) {
					NSDictionary *d = [NSDictionary dictionaryWithObjectsAndKeys:bones, kBonesFilename,
									   md5Bad, kBonesMd5, nil];
					[badBones addObject:d];
					[[NSFileManager defaultManager] removeItemAtPath:bones error:&error];
					[[NSFileManager defaultManager] removeItemAtPath:file error:&error];
				}
			}
		}
	}
	if (badBones.count > 0) {
		badBonesSeen = YES;
		NSString *message = @"There have been bad bones detected and removed.";
		message = [message stringByAppendingString:@"Please mail them to the Hearse team now."];
		UIAlertView *alert = [[UIAlertView alloc] initWithTitle:@"Bad Bones" message:message
													   delegate:self cancelButtonTitle:@"Mail"
											  otherButtonTitles:@"Play", nil];
		[alert show];
	}
	return badBonesSeen;
}

- (void) mailBadBones {
	NSString *recipients = @"mailto:nethackhearse@gmail.com?cc=jeff@futureshocksoftware.com&subject=Bad bones files";
	NSString *body = @"&body=\n";
	for (NSDictionary *d in badBones) {
		body = [body stringByAppendingFormat:@"File: %@ md5: %@\n",
				[d objectForKey:kBonesFilename], [d objectForKey:kBonesMd5]];
	}
	
	NSString *email = [NSString stringWithFormat:@"%@%@", recipients, body];
	email = [email stringByAddingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
	
	[[UIApplication sharedApplication] openURL:[NSURL URLWithString:email]];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
	if (buttonIndex == 0) {
		[self mailBadBones];
	} else {
		[self launchNetHack];
		[self launchHearse];
	}
	[badBones release];
}

- (void)dealloc {
    [window release];
    [super dealloc];
}

@end
