/* CoreLocation, the part Relish's programs use. Written for relish (MIT). */
#import <Foundation/Foundation.h>
typedef double CLLocationDegrees, CLLocationDistance, CLLocationAccuracy, CLLocationDirection, CLLocationSpeed;
typedef struct { CLLocationDegrees latitude, longitude; } CLLocationCoordinate2D;
extern CLLocationCoordinate2D CLLocationCoordinate2DMake(CLLocationDegrees latitude, CLLocationDegrees longitude);
@interface CLLocation : NSObject
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)c altitude:(CLLocationDistance)altitude horizontalAccuracy:(CLLocationAccuracy)h
    verticalAccuracy:(CLLocationAccuracy)v timestamp:(NSDate *)t;
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)c altitude:(CLLocationDistance)altitude horizontalAccuracy:(CLLocationAccuracy)h
    verticalAccuracy:(CLLocationAccuracy)v course:(CLLocationDirection)course speed:(CLLocationSpeed)speed timestamp:(NSDate *)t;
@property (readonly) CLLocationCoordinate2D coordinate;
@end
