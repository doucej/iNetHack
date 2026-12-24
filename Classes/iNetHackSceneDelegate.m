//
//  iNetHackSceneDelegate.m
//  iNetHack2
//
//  Minimal scene lifecycle bridge; see header.
//

#import "iNetHackSceneDelegate.h"
#import "iNethackAppDelegate.h"

@implementation iNetHackSceneDelegate

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    if (![scene isKindOfClass:[UIWindowScene class]]) {
        return;
    }
    // With a UIApplicationSceneManifest present, UIKit uses the scene
    // lifecycle and never loads NSMainNibFile automatically. The app delegate
    // lives inside MainWindow.nib, so load it ourselves with the running
    // UIApplication as File's Owner: this instantiates the nib's
    // iNethackAppDelegate and connects it as the app delegate *before* UIKit
    // delivers applicationDidFinishLaunching: to it (scene willConnect runs
    // first). Without this the app launches into a black screen with no
    // delegate, no window, and no NetHack directory setup.
    NSLog(@"iNetHack2: scene willConnect, app.delegate=%@", [UIApplication sharedApplication].delegate);
    UIApplication *app = [UIApplication sharedApplication];
    if (app.delegate == nil) {
        [[[NSBundle mainBundle] loadNibNamed:@"MainWindow" owner:app options:nil] lastObject];
        // UIApplication.delegate is declared `assign` (unsafe unretained).
        // In the normal nib-launch flow something in the nib's object graph
        // kept the delegate alive; with a manual load nothing does, so the
        // delegate was deallocated as soon as the autorelease pool drained
        // (zombie pointer -> SIGSEGV, and applicationDidFinishLaunching: was
        // never delivered). Retain it for the lifetime of the app.
        id del = app.delegate;
        if (del != nil) {
            CFRetain((CFTypeRef)del);
        }
    }
    NSLog(@"iNetHack2: after nib load, app.delegate=%@", app.delegate);
    // UIKit only delivers applicationDidFinishLaunching: if the app delegate
    // already existed when the launch sequence reached that point. Since the
    // delegate is only created now (during first scene connection), UIKit
    // never calls it — invoke it manually, exactly once (the delegate guards
    // against double execution).
    static BOOL sDidCallFinishLaunching = NO;
    id del = app.delegate;
    if (!sDidCallFinishLaunching && [del respondsToSelector:@selector(applicationDidFinishLaunching:)]) {
        sDidCallFinishLaunching = YES;
        [del applicationDidFinishLaunching:app];
    }
    // Defer one turn of the runloop: the app delegate's window (from the
    // MainWindow nib) may not exist yet when the scene connects.
    __weak UIScene *weakScene = scene;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIScene *strongScene = weakScene;
        if (![strongScene isKindOfClass:[UIWindowScene class]]) {
            return;
        }
        iNethackAppDelegate *appDelegate = (iNethackAppDelegate *)[[UIApplication sharedApplication] delegate];
        // Hand the app's original window over to the scene so it renders on screen.
        UIWindow *window = appDelegate.window;
        if (window && self.window == nil) {
            window.windowScene = (UIWindowScene *)strongScene;
            self.window = window;
        }
    });
}

- (void)sceneDidDisconnect:(UIScene *)scene {
}

- (void)sceneDidBecomeActive:(UIScene *)scene {
}

- (void)sceneWillResignActive:(UIScene *)scene {
}

- (void)sceneDidEnterBackground:(UIScene *)scene {
}

- (void)sceneWillEnterForeground:(UIScene *)scene {
}

@end