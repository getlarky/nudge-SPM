//
//  LocationDelegate.swift
//  FBSnapshotTestCase
//
//  Created by Evan Snyder on 9/20/18.
//

// Needs debugging

#if GEO_ENABLED

import Foundation
import CoreLocation
import UIKit

private let fileName = "LocationManagerDelegate.swift"


class LocationManagerDelegate: NSObject, @preconcurrency CLLocationManagerDelegate {
    private var locationManager = CLLocationManager()
    private final var MAXIMUM_UNCERTAINTY_FOR_USE = 100.0
    // MOB-666: do not send ABLADs for fixes above this speed - reduces volume from highway driving
    // without affecting walking/stationary detection, which sit well below this threshold. An
    // invalid speed reading (-1, per CLLocation.speed docs) is never > this, so it can't be capped.
    private final let SPEED_CAP_MPS = 9.0
    // MOB-666: while the gate is skipping fixes, request best accuracy so the first fix after
    // slowing down (or parking) is precise enough to pass MAXIMUM_UNCERTAINTY_FOR_USE. At the
    // org default (kilometer), older single-band GPS iPhones often deliver only coarse Wi-Fi/cell
    // fixes once stopped, so no ABLAD went out until the phone was moved. Restored to the org
    // accuracy as soon as an ABLAD is sent, or after SPEED_GATE_ACCURACY_TIMEOUT without a fast fix.
    private var accuracyRaisedForSpeedGate = false
    // Parking within the distance filter of the last fast fix, or somewhere with poor signal, can
    // mean no ABLAD until the phone next moves. Without this limit GPS would stay at best accuracy
    // the whole time.
    private final let SPEED_GATE_ACCURACY_TIMEOUT: TimeInterval = 180
    // Set once the manager exists, so an opt-out can stop it without creating one.
    @MainActor private(set) static var current: LocationManagerDelegate?
    public var locationCallback: (() -> Void)? = nil
    
    private final var desiredAccuracies = [
        kCLLocationAccuracyBestForNavigation,
        kCLLocationAccuracyBest,
        kCLLocationAccuracyKilometer,
        kCLLocationAccuracyThreeKilometers
    ]
    
    // changed to actor for Swift 6
    public actor LocationManagerAccess {
        @MainActor static let SharedManager = LocationManagerDelegate()
    }
    
    var logger = CustomLog()
    
    private override init () {
        super.init()
        self.locationManager.delegate = self

        self.locationManager.desiredAccuracy = desiredAccuracies[KeyValueStore.getInt(key: KeyValueStore.orgDesiredAccuracy)]

        self.locationManager.distanceFilter = KeyValueStore.getDouble(key: KeyValueStore.orgDistanceFilter)
//        logger.infoLocationTracking(message: "TEST: \(self.locationManager.distanceFilter) \(self.locationManager.desiredAccuracy)")
        self.locationManager.allowsBackgroundLocationUpdates = LocationManagerDelegate.authorizationStatus(of: locationManager) == .authorizedAlways
        self.locationManager.showsBackgroundLocationIndicator = false
        self.locationManager.pausesLocationUpdatesAutomatically = false
        logger.infoLocationTracking(message: "------- Location Manager Delegate initialized ------------")
    }
    
    @MainActor
    public func startMonitoringLocation() {
        logger.debugLocationTracking(message: "startMonitoringLocation() method called")
        LocationManagerDelegate.current = self

        // Also reached from didChangeAuthorization, so a permission change can't restart tracking
        // for a user who has opted out.
        guard KeyValueStore.getBoolean(key: KeyValueStore.isNudgeEnabled) else {
            logger.infoLocationTracking(message: "Nudge is disabled, not starting location updates")
            stopMonitorinLocation()
            return
        }

        let status = LocationManagerDelegate.authorizationStatus(of: locationManager)
        let timesPrompted = KeyValueStore.getInt(key: KeyValueStore.howManyTimesPrompted)

        // Already fully authorized
        if status == .authorizedAlways {
            startUpdating()
            return
        }

        // WhenInUse granted, if flagged from a previous session, request Always upgrade now
        // Otherwise flag it so we request on the next launch (avoids back-to-back prompts)
        if status == .authorizedWhenInUse {
            if KeyValueStore.getBoolean(key: KeyValueStore.needsAlwaysUpgrade) {
                KeyValueStore.putBoolean(key: KeyValueStore.needsAlwaysUpgrade, value: false)
                locationManager.requestAlwaysAuthorization()
            } else {
                KeyValueStore.putBoolean(key: KeyValueStore.needsAlwaysUpgrade, value: true)
            }
            startUpdating()
            return
        }

        // Restricted — nothing we can do
        if status == .restricted {
            logger.errorLocationTracking(message: "Location permissions restricted")
            return
        }

        // notDetermined or denied — show disclosure if conditions met:
        // - First time ever (timesPrompted == 0), OR
        // - Shown once before but not accepted, and 1+ month has passed
        let now = Date().timeIntervalSince1970
        let oneMonth = 2628000.0
        let lastPrompt = KeyValueStore.getDouble(key: KeyValueStore.lastPermissionsPromptTime)
        let timeElapsed = lastPrompt < (now - oneMonth)

        let canShowDisclosure = timesPrompted == 0 || (timesPrompted == 1 && timeElapsed)
        guard canShowDisclosure else { return }

        KeyValueStore.putDouble(key: KeyValueStore.lastPermissionsPromptTime, value: now)
        KeyValueStore.putInt(key: KeyValueStore.howManyTimesPrompted, value: timesPrompted + 1)

        if KeyValueStore.getBoolean(key: KeyValueStore.showLocationDialog) {
            showDisclosureDialog {
                self.locationManager.requestWhenInUseAuthorization()
            }
        } else {
            logger.debugLocationTracking(message: "Requesting Always Location Permission")
            locationManager.requestAlwaysAuthorization()
        }
    }
    
        
        // MARK: - Helpers

        // The class-level CLLocationManager.authorizationStatus() is deprecated since iOS 14;
        // the per-manager property reports the same app-wide status.
        static func authorizationStatus(of manager: CLLocationManager) -> CLAuthorizationStatus {
            if #available(iOS 14.0, *) {
                return manager.authorizationStatus
            }
            // iOS 13 only. Called through a protocol so the deprecated API doesn't warn on
            // toolchains whose minimum deployment target is already past iOS 14.
            return (CLLocationManager.self as LegacyAuthorizationStatusProviding.Type).authorizationStatus()
        }

        private func startUpdating() {
            locationManager.startUpdatingLocation()
            locationManager.startMonitoringSignificantLocationChanges()
            logger.infoLocationTracking(message: "------- Start Location Monitoring ------------")
        }
        
        @MainActor
        private func showDisclosureDialog(onOK: @escaping () -> Void) {
            let alert = UIAlertController(
                title: KeyValueStore.getString(key: KeyValueStore.orgLocationDialogTitle),
                message: KeyValueStore.getString(key: KeyValueStore.orgLocationDialogBody),
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "Next", style: .default) { _ in
                onOK()
            })
            
            
            if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let rootVC = scene.windows.first?.rootViewController {
                rootVC.present(alert, animated: true)
            }
        }
    
    @MainActor
    func locationManager(_ manager: CLLocationManager,
                         didChangeAuthorization status: CLAuthorizationStatus) {
        logger.debugLocationTracking(message: "------- Location Manager didChangeAuthorization ------------")
        switch status {
            case .restricted, .denied:
                self.locationManager.stopMonitoringSignificantLocationChanges()
                self.locationManager.stopUpdatingLocation()
                NudgeGeo.setLocationPermissions(result: "Restricted or Denied")
                NudgeGeo.setKeyValueStoreLocationPermissionDefault();
                if let callable = locationCallback {
                    callable()
                }
                break
                
            case .authorizedAlways:
                locationManager.allowsBackgroundLocationUpdates = true
                startMonitoringLocation()
                NudgeGeo.setLocationPermissions(result: "Always")
                NudgeGeo.setKeyValueStoreLocationPermissionDefault()
                if let callable = locationCallback {
                    callable()
                }
                break

            case .authorizedWhenInUse:
                locationManager.allowsBackgroundLocationUpdates = false
                startMonitoringLocation()
                NudgeGeo.setLocationPermissions(result: "Restricted or Denied")
                NudgeGeo.setKeyValueStoreLocationPermissionDefault()
                if let callable = locationCallback {
                    callable()
                }
                break
                
            case .notDetermined:
                break
            default:
                break
        }
    }
    
    
    public func stopMonitorinLocation(){
        self.locationManager.stopMonitoringSignificantLocationChanges()
        self.locationManager.stopUpdatingLocation()
        restoreOrgAccuracy()
    }

    // Resumes after an opt-out is reversed. Unlike startMonitoringLocation() this never prompts.
    func resumeIfAuthorized() {
        let status = LocationManagerDelegate.authorizationStatus(of: locationManager)
        guard status == .authorizedAlways || status == .authorizedWhenInUse else { return }
        startUpdating()
    }

    @objc private func restoreOrgAccuracy() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(restoreOrgAccuracy), object: nil)
        guard accuracyRaisedForSpeedGate else { return }
        accuracyRaisedForSpeedGate = false
        locationManager.desiredAccuracy = desiredAccuracies[KeyValueStore.getInt(key: KeyValueStore.orgDesiredAccuracy)]
        logger.debugLocationTracking(message: "Speed gate ended: restored org accuracy")
    }
    
    func locationManager(_ manager: CLLocationManager,  didUpdateLocations locations: [CLLocation]) {
        logger.debugLocationTracking(message:"------- Location Update ------------")
        // Never send a location once the user has opted out.
        guard KeyValueStore.getBoolean(key: KeyValueStore.isNudgeEnabled) else {
            logger.infoLocationTracking(message: "Nudge is disabled, stopping location updates")
            stopMonitorinLocation()
            return
        }
        guard let lastLocation = locations.last else {
            NSLog("Error with Location Update: no last location found")
            return
        }
        let uncertainty = lastLocation.horizontalAccuracy
        var paramsDict = [String:Any]()
        let withinSpeedCap = lastLocation.speed <= SPEED_CAP_MPS
        if (uncertainty < MAXIMUM_UNCERTAINTY_FOR_USE) && withinSpeedCap {
            let lat = lastLocation.coordinate.latitude
            let lng = lastLocation.coordinate.longitude
            KeyValueStore.putDouble(key: KeyValueStore.Location.latitude, value: lat)
            KeyValueStore.putDouble(key: KeyValueStore.Location.longitude, value: lng)
            paramsDict["latitude"] = lat
            paramsDict["longitude"] = lng
            paramsDict["speed"] = lastLocation.speed
            let formatter = DateFormatter()
            formatter.dateFormat = Constants.dateFormat
            paramsDict["date_time"] = formatter.string(from: Date())
            paramsDict["organization_id"] = KeyValueStore.getString(key: KeyValueStore.organizationId)
            paramsDict["device_id"] = KeyValueStore.getString(key: KeyValueStore.deviceId)
            paramsDict["user_id"] = KeyValueStore.getString(key: KeyValueStore.userId)
            paramsDict["device_platform"] = KeyValueStore.devicePlatform
            
            let url = EnvironmentUtils.getNudgeURL(service: EnvironmentUtils.Service.CORE.rawValue) + Constants.Core.Endpoints.actionsByLocationAndDatetime
            let text = "actionsByLocationAndDatetime postData is " + paramsDict.description
            logger.debugLocationTracking(message: text)
            
            let paramsData = Params(paramsData: paramsDict)

            restoreOrgAccuracy()

            HttpClientApi.instance().makeAPICall(url: url, params:paramsData, method: .POST, success: { (data, response, error) in
            }, failure: { (_, response, _) in
                NudgeGeo.logger.infoLocationTracking(message: "actionsByLocationAndDatetime failure \(String(describing: response?.statusCode))")
            })
        } else if lastLocation.speed > SPEED_CAP_MPS {
            logger.debugLocationTracking(message: "Skipping ABLAD: speed \(lastLocation.speed) m/s exceeds cap \(SPEED_CAP_MPS) m/s")
            if !accuracyRaisedForSpeedGate {
                accuracyRaisedForSpeedGate = true
                locationManager.desiredAccuracy = kCLLocationAccuracyBest
                logger.debugLocationTracking(message: "Speed gate active: raised accuracy to best until next ABLAD")
            }
            // Restart the countdown on every fast fix, so it only runs out after driving has stopped.
            NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(restoreOrgAccuracy), object: nil)
            perform(#selector(restoreOrgAccuracy), with: nil, afterDelay: SPEED_GATE_ACCURACY_TIMEOUT)
        }
    }
    
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        NudgeGeo.logger.errorLocationTracking(message: "locationMananger did fail with error: \(error.localizedDescription)")
        if let error = error as? CLError, error.code == .denied {
            manager.stopUpdatingLocation()
            manager.stopMonitoringSignificantLocationChanges()
            return
        }
    }
    

}

private protocol LegacyAuthorizationStatusProviding {
    static func authorizationStatus() -> CLAuthorizationStatus
}

extension CLLocationManager: LegacyAuthorizationStatusProviding {}

func checkIfLocationServicesEnabled() -> Bool {
    
    if !CLLocationManager.locationServicesEnabled() {
        NudgeGeo.logger.debugLocationTracking(message: "Location Services Disabled")
        return false
    }
    NudgeGeo.logger.debugLocationTracking(message: "Location Services Enabled")
    return true
}

#endif

