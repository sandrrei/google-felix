// Felix: prints the phone's position for felix-waydroid-gps ("POS lat lon accuracy").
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
                  p.horizontalAccuracyValid ? p.horizontalAccuracy.toFixed(1) : -1)
    }
  }
}
