//
//  iNetHackSceneDelegate.h
//  iNetHack2
//
//  Minimal bridge from the legacy UIApplication/UIApplicationMain window
//  lifecycle to the UIWindowScene lifecycle that UIKit requires for apps
//  built with the iOS 26+ SDKs ("UIScene life cycle is required").
//  The app itself keeps using its window/rootViewController as before.
//

#import <UIKit/UIKit.h>

@interface iNetHackSceneDelegate : UIResponder <UIWindowSceneDelegate>

@property (nonatomic, strong, nullable) UIWindow *window;

@end