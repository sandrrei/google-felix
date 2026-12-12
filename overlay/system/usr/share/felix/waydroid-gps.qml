// Felix: prints the phone's position for felix-waydroid-gps:
// "POS lat lon accuracy altitude speed bearing" (accuracy -1 and the last three
// "nan" when the GPS does not give them; speed in m/s, bearing in degrees).
import QtQuick 2.0
import QtPositioning 5.2
Item {
  PositionSource {
    active: true
    updateInterval: 1000
    preferredPositioningMethods: PositionSource.AllPositioningMethods
    onPositionChanged: {
      var p = position, c = p.coordinate
      if (!p.latitudeValid || !p.longitudeValid) return
      console.log("POS", c.latitude.toFixed(7), c.longitude.toFixed(7),
                  p.horizontalAccuracyValid ? p.horizontalAccuracy.toFixed(1) : -1,
                  p.altitudeValid ? c.altitude.toFixed(1) : "nan",
                  p.speedValid ? p.speed.toFixed(2) : "nan",
                  p.directionValid ? p.direction.toFixed(1) : "nan")
    }
  }
}
