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