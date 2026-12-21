import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:customer/constant/collection_name.dart';
import 'package:customer/constant/constant.dart';
import 'package:customer/models/order_model.dart';
import 'package:customer/models/user_model.dart';
import 'package:customer/utils/fire_store_utils.dart';
import 'package:flutter/material.dart';

import 'package:flutter_map/flutter_map.dart' as flutterMap;
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' as location;

class LiveTrackingController extends GetxController {
  GoogleMapController? mapController;
  final flutterMap.MapController osmMapController = flutterMap.MapController();

  @override
  void onInit() {
    addMarkerSetup();
    getArgument();
    super.onInit();
  }

  @override
  void onClose() {
    // Clean up controllers, listeners and cancel any running animations.
    _etaTimer?.cancel();
    _trackingRefreshTimer?.cancel();
    _orderSub?.cancel();
    _driverSub?.cancel();
    mapController = null;
    _cancelGoogleAnim();
    _cancelOsmAnim();
    super.onClose();
  }

  // ---------- existing reactive fields ----------
  Rx<OrderModel> orderModel = OrderModel().obs;
  Rx<UserModel> driverUserModel = UserModel().obs;
  RxBool isLoading = true.obs;
  Timer? _etaTimer;
  Timer? _trackingRefreshTimer;
  bool _isTrackingRefreshInProgress = false;
  final RxInt refreshPulse = 0.obs;
  DateTime? _preparationStartedAt;

  @override
  void onReady() {
    super.onReady();
    _etaTimer = Timer.periodic(const Duration(seconds: 1), (_) => update());
  }


  /// ETA = preparation time + 10 minute buffer + 2 minutes per km.
  double get deliveryDistanceKm {
    final vendorLat = orderModel.value.vendor?.latitude;
    final vendorLng = orderModel.value.vendor?.longitude;
    final customerLat = orderModel.value.address?.location?.latitude;
    final customerLng = orderModel.value.address?.location?.longitude;
    if (vendorLat == null || vendorLng == null || customerLat == null || customerLng == null) return 0;
    // Keep ETA consistent with the Home Screen card: use the same straight-line
    // coordinate distance on both screens, independent of map route loading.
    return _calculateDistanceMeters(vendorLat, vendorLng, customerLat, customerLng) / 1000;
  }

  int get preparationMinutes {
    // Restaurant app stores this value as HH:MM (e.g. 00:12 = 12 minutes).
    final raw = orderModel.value.estimatedTimeToPrepare?.toString().trim() ?? '';
    final parts = raw.split(':');
    if (parts.length == 2) {
      final hours = int.tryParse(parts[0].trim()) ?? 0;
      final minutes = int.tryParse(parts[1].trim()) ?? 0;
      return (hours * 60 + minutes).clamp(0, 24 * 60);
    }
    final parsed = int.tryParse(raw);
    return parsed == null || parsed <= 0 ? 10 : parsed;
  }

  DateTime? get preparationStartedAt => _preparationStartedAt;

  // Read the preparation timestamp directly from the Firestore document.
  // The customer app's OrderModel may not declare this optional field, even
  // though the restaurant app writes it to the order document.
  DateTime? _readPreparationStart(Map<String, dynamic> data) {
    final dynamic value = data['preparationStartedAt'];
    if (value == null) return null;
    try {
      if (value is DateTime) return value;
      return value.toDate() as DateTime;
    } catch (_) {
      try {
        return DateTime.tryParse(value.toString());
      } catch (_) {
        return null;
      }
    }
  }

  int get remainingPreparationSeconds {
    final start = preparationStartedAt;
    if (start == null) return preparationMinutes * 60;
    return (preparationMinutes * 60 - DateTime.now().difference(start).inSeconds).clamp(0, preparationMinutes * 60);
  }

  int get estimatedArrivalSeconds {
    if (orderModel.value.status == Constant.orderCompleted) return 0;
    // Build the original estimate once from preparation + buffer + distance,
    // then subtract real elapsed time every second so the ETA visibly counts down.
    final totalEstimate = preparationMinutes * 60 + (10 * 60) + (deliveryDistanceKm * 2 * 60).ceil();
    final startedAt = preparationStartedAt;
    final elapsed = startedAt == null ? 0 : DateTime.now().difference(startedAt).inSeconds;
    return (totalEstimate - elapsed).clamp(0, totalEstimate);
  }

  int get lateBySeconds {
    final totalEstimate = preparationMinutes * 60 + (10 * 60) + (deliveryDistanceKm * 2 * 60).ceil();
    final startedAt = preparationStartedAt;
    if (startedAt == null) return 0;
    final elapsed = DateTime.now().difference(startedAt).inSeconds;
    return (elapsed - totalEstimate).clamp(0, 1 << 31);
  }

  bool get isLate => lateBySeconds > 0;

  int get estimatedArrivalMinutes => (estimatedArrivalSeconds / 60).ceil();

  Rx<location.LatLng> source = location.LatLng(21.1702, 72.8311).obs; // Start (e.g., Surat)
  Rx<location.LatLng> current = location.LatLng(21.1800, 72.8400).obs; // Moving marker
  Rx<location.LatLng> destination = location.LatLng(21.2000, 72.8600).obs; // Destination

  // ---------- animation helpers ----------
  LatLng? _oldGooglePos;
  location.LatLng? _oldOsmPos;

  // Keys to cancel previous animation loops
  int _googleAnimKey = 0;
  int _osmAnimKey = 0;

  // Anim timers / controllers
  Timer? _googleAnimTimer;
  Timer? _osmAnimTimer;

  // Camera follow throttle
  DateTime _lastCameraFollow = DateTime.fromMillisecondsSinceEpoch(0);
  final Duration cameraFollowThrottle = const Duration(milliseconds: 200);

  // Movement threshold (meters) below which we snap instead of animate
  final double snapThresholdMeters = 0.5;

  // ---------- Firestore listeners & route-fetch throttle ----------
  StreamSubscription? _orderSub;
  StreamSubscription? _driverSub;

  // The route (polyline) is only re-fetched when the delivery leg changes
  // (order status) or the throttle window elapses — NOT on every GPS ping.
  // This is what removes the per-ping Google Directions API billing.
  String? _lastRouteStatus;
  DateTime _lastRouteFetch = DateTime.fromMillisecondsSinceEpoch(0);
  final Duration _routeMinInterval = const Duration(seconds: 60);

  // ---------- initialization from arguments & Firestore listeners ----------
  Future<void> getArgument() async {
    dynamic argumentData = Get.arguments;
    if (argumentData != null) {
      orderModel.value = argumentData['orderModel'];
      // Single order-doc listener; stored so it can be cancelled in onClose().
      _orderSub = FireStoreUtils.fireStore.collection(CollectionName.restaurantOrders).doc(orderModel.value.id).snapshots().listen((event) {
        final data = event.data();
        if (data == null) return;
        final previousDriverId = orderModel.value.driverID;
        final previousStatus = orderModel.value.status;
        _preparationStartedAt = _readPreparationStart(data);
        orderModel.value = OrderModel.fromJson(data);
        if (previousDriverId != orderModel.value.driverID ||
            previousStatus != orderModel.value.status ||
            _driverSub == null) {
          _handleOrderUpdate();
        }
      });

      // Attach the driver listener immediately using the order passed to this screen.
      _handleOrderUpdate();

      // Poll Firestore every 10 seconds as a fallback to the live snapshot listener.
      _trackingRefreshTimer?.cancel();
      _trackingRefreshTimer = Timer.periodic(
        const Duration(seconds: 10),
            (_) => refreshTrackingNow(),
      );
    }

    isLoading.value = false;
    update();
  }

  /// Refresh order + rider data every 10 seconds.
  /// The snapshot listeners remain active; this is a fallback refresh and also
  /// triggers the refresh icon animation on the tracking screen.
  Future<void> refreshTrackingNow() async {
    if (_isTrackingRefreshInProgress) return;
    _isTrackingRefreshInProgress = true;
    refreshPulse.value++;

    final orderId = orderModel.value.id;
    if (orderId == null || orderId.isEmpty) {
      _isTrackingRefreshInProgress = false;
      update();
      return;
    }

    try {
      final previousDriverId = orderModel.value.driverID;
      final previousStatus = orderModel.value.status;

      final orderSnapshot = await FireStoreUtils.fireStore
          .collection(CollectionName.restaurantOrders)
          .doc(orderId)
          .get();

      final orderData = orderSnapshot.data();
      if (orderData != null) {
        _preparationStartedAt = _readPreparationStart(orderData);
        orderModel.value = OrderModel.fromJson(orderData);
      }

      if (orderModel.value.status == Constant.orderCompleted) {
        _trackingRefreshTimer?.cancel();
        _trackingRefreshTimer = null;
        _cancelGoogleAnim();
        _cancelOsmAnim();
        update();
        return;
      }

      if (previousDriverId != orderModel.value.driverID ||
          previousStatus != orderModel.value.status ||
          _driverSub == null) {
        _handleOrderUpdate();
      }

      final driverId = orderModel.value.driverID;
      if (driverId != null && driverId.isNotEmpty) {
        final driverSnapshot = await FireStoreUtils.fireStore
            .collection(CollectionName.users)
            .doc(driverId)
            .get();
        final driverData = driverSnapshot.data();
        if (driverData != null) {
          driverUserModel.value = UserModel.fromJson(driverData);
          _handleDriverUpdate();
        }
      }
    } catch (e) {
      debugPrint('Live tracking refresh failed: $e');
    } finally {
      _isTrackingRefreshInProgress = false;
      update();
    }
  }

  /// Immediately re-fetch the latest order data and recalculate the ETA.
  /// The existing snapshot listener remains active for subsequent live updates.
  Future<void> refreshEtaNow() async {
    final orderId = orderModel.value.id;
    if (orderId == null || orderId.isEmpty) {
      update();
      return;
    }
    try {
      final snapshot = await FireStoreUtils.fireStore
          .collection(CollectionName.restaurantOrders)
          .doc(orderId)
          .get();
      final data = snapshot.data();
      if (data != null) {
        _preparationStartedAt = _readPreparationStart(data);
        orderModel.value = OrderModel.fromJson(data);
        _handleOrderUpdate();
      }
    } catch (e) {
      debugPrint('ETA refresh failed: $e');
    } finally {
      update();
    }
  }

  void _handleOrderUpdate() {
    if (orderModel.value.status == Constant.orderCompleted) {
      _cancelGoogleAnim();
      _cancelOsmAnim();
      _driverSub?.cancel();
      _driverSub = null;
      Get.back();
      return;
    }

    final String? driverId = orderModel.value.driverID;
    if (driverId != null && driverId.isNotEmpty) {
      // Re-subscribe to a SINGLE driver listener. Previously a new listener was
      // attached on every order-doc change and never cancelled, so multiple
      // listeners stacked up and fought over the marker animation (jitter) while
      // multiplying Firestore reads. Cancel the old one before re-subscribing.
      _driverSub?.cancel();
      _driverSub = FireStoreUtils.fireStore.collection(CollectionName.users).doc(driverId).snapshots().listen((event) {
        final data = event.data();
        if (data == null) return;
        driverUserModel.value = UserModel.fromJson(data);
        _handleDriverUpdate();
      });
    }
  }

  void _handleDriverUpdate() {
    final loc = driverUserModel.value.location;
    if (loc == null) return;
    final double rotation = double.tryParse(driverUserModel.value.rotation.toString()) ?? 0.0;
    final String status = orderModel.value.status ?? '';

    if (Constant.selectedMapType != 'osm') {
      // Fetch a fresh Directions route only when needed; the marker still
      // animates smoothly along the last-known route on every ping below.
      if (_shouldFetchRoute(status)) {
        _fetchGoogleRoute(status);
      }
    } else {
      current.value = location.LatLng(loc.latitude ?? 0.0, loc.longitude ?? 0.0);
      _updateOsmEndpoints(status);
      if (_shouldFetchRoute(status)) {
        _fetchOsmRoute(status);
      }
    }

    onDriverLocationUpdate(lat: loc.latitude, lng: loc.longitude, rotation: rotation);
  }

  // Returns true only when the route genuinely needs re-fetching.
  bool _shouldFetchRoute(String status) {
    final now = DateTime.now();
    final bool statusChanged = status != _lastRouteStatus;
    final bool intervalElapsed = now.difference(_lastRouteFetch) >= _routeMinInterval;
    final bool haveRoute = Constant.selectedMapType != 'osm' ? polyLines.isNotEmpty : routePoints.isNotEmpty;
    if (!statusChanged && !intervalElapsed && haveRoute) return false;
    _lastRouteStatus = status;
    _lastRouteFetch = now;
    return true;
  }

  void _fetchGoogleRoute(String status) {
    final loc = driverUserModel.value.location;
    if (loc == null) return;
    if (status == Constant.orderShipped) {
      getPolyline(
          sourceLatitude: loc.latitude,
          sourceLongitude: loc.longitude,
          destinationLatitude: orderModel.value.vendor?.latitude,
          destinationLongitude: orderModel.value.vendor?.longitude);
    } else if (status == Constant.orderInTransit) {
      getPolyline(
          sourceLatitude: loc.latitude,
          sourceLongitude: loc.longitude,
          destinationLatitude: orderModel.value.address?.location?.latitude,
          destinationLongitude: orderModel.value.address?.location?.longitude);
    } else {
      getPolyline(
          sourceLatitude: orderModel.value.address?.location?.latitude,
          sourceLongitude: orderModel.value.address?.location?.longitude,
          destinationLatitude: orderModel.value.vendor?.latitude,
          destinationLongitude: orderModel.value.vendor?.longitude);
    }
  }

  void _updateOsmEndpoints(String status) {
    // Endpoints are cheap local state (drive the pickup/dropoff markers), so
    // they are refreshed every ping even though the route fetch is throttled.
    source.value = location.LatLng(orderModel.value.vendor?.latitude ?? 0.0, orderModel.value.vendor?.longitude ?? 0.0);
    destination.value = location.LatLng(orderModel.value.address?.location?.latitude ?? 0.0, orderModel.value.address?.location?.longitude ?? 0.0);
  }

  void _fetchOsmRoute(String status) {
    if (status == Constant.orderInTransit) {
      awaitFetchRouteAndAnimateOSM(current.value, destination.value);
    } else {
      awaitFetchRouteAndAnimateOSM(current.value, source.value);
    }
  }

  Future<void> awaitFetchRouteAndAnimateOSM(location.LatLng cur, location.LatLng dest) async {
    await fetchRoute(cur, dest);
  }

  // ---------- route fetching (OSRM) ----------
  RxList<location.LatLng> routePoints = <location.LatLng>[].obs;

  Future<void> fetchRoute(location.LatLng source, location.LatLng destination) async {
    final url = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/${source.longitude},${source.latitude};${destination.longitude},${destination.latitude}?overview=full&geometries=geojson',
    );

    final response = await http.get(url);

    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      final geometry = decoded['routes'][0]['geometry']['coordinates'];

      routePoints.clear();
      for (var coord in geometry) {
        final lon = coord[0];
        final lat = coord[1];
        routePoints.add(location.LatLng(lat, lon));
      }
      update();
    } else {
      print("Failed to get route: ${response.body}");
    }
  }

  // ---------- icons & marker setup ----------
  BitmapDescriptor? departureIcon;
  BitmapDescriptor? destinationIcon;
  BitmapDescriptor? driverIcon;

  void addMarkerSetup() async {
    if (Constant.selectedMapType != 'osm') {
      final Uint8List departure = await Constant().getBytesFromAsset('assets/images/pickup.png', 100);
      final Uint8List destination = await Constant().getBytesFromAsset('assets/images/dropoff.png', 100);
      final Uint8List driver = await Constant().getBytesFromAsset('assets/images/food_delivery.png', 100);
      departureIcon = BitmapDescriptor.fromBytes(departure);
      destinationIcon = BitmapDescriptor.fromBytes(destination);
      driverIcon = BitmapDescriptor.fromBytes(driver);
    } else {
      // OSM: we use Image.asset inside marker builder (no extra setup required)
    }
  }

  // ---------- polyline & map state for Google ----------
  RxMap<MarkerId, Marker> markers = <MarkerId, Marker>{}.obs;
  RxMap<PolylineId, Polyline> polyLines = <PolylineId, Polyline>{}.obs;
  PolylinePoints polylinePoints = PolylinePoints(apiKey: Constant.mapAPIKey);

  void _addPolyLine(List<LatLng> polylineCoordinates) {
    PolylineId id = const PolylineId("poly");
    Polyline polyline = Polyline(
      polylineId: id,
      points: polylineCoordinates,
      consumeTapEvents: true,
      startCap: Cap.roundCap,
      width: 6,
    );
    polyLines[id] = polyline;
    // updateCameraLocation();
    update();
  }

  void getPolyline({required double? sourceLatitude, required double? sourceLongitude, required double? destinationLatitude, required double? destinationLongitude}) async {
    if (sourceLatitude != null && sourceLongitude != null && destinationLatitude != null && destinationLongitude != null) {
      List<LatLng> polylineCoordinates = [];
      PolylineRequest polylineRequest = PolylineRequest(
        origin: PointLatLng(sourceLatitude, sourceLongitude),
        destination: PointLatLng(destinationLatitude, destinationLongitude),
        mode: TravelMode.driving,
      );

      PolylineResult result = await polylinePoints.getRouteBetweenCoordinates(request: polylineRequest);
      if (result.points.isNotEmpty) {
        for (var point in result.points) {
          polylineCoordinates.add(LatLng(point.latitude, point.longitude));
        }
      } else {
        print(result.errorMessage.toString());
      }

      // Set markers depending on order status
      if (orderModel.value.status == Constant.orderShipped) {
        _setOrUpdateMarker(
          id: 'Driver',
          position: LatLng(driverUserModel.value.location!.latitude!, driverUserModel.value.location!.longitude!),
          descriptor: driverIcon,
          rotation: double.tryParse(driverUserModel.value.rotation.toString()) ?? 0.0,
        );
        _setOrUpdateMarker(
          id: 'Departure',
          position: LatLng(orderModel.value.vendor!.latitude!, orderModel.value.vendor!.longitude!),
          descriptor: departureIcon,
          rotation: 0.0,
        );
      } else if (orderModel.value.status == Constant.orderInTransit) {
        _setOrUpdateMarker(
          id: 'Driver',
          position: LatLng(driverUserModel.value.location!.latitude!, driverUserModel.value.location!.longitude!),
          descriptor: driverIcon,
          rotation: double.tryParse(driverUserModel.value.rotation.toString()) ?? 0.0,
        );
        _setOrUpdateMarker(
          id: 'Destination',
          position: LatLng(orderModel.value.address!.location!.latitude!, orderModel.value.address!.location!.longitude!),
          descriptor: destinationIcon,
          rotation: 0.0,
        );
      } else {
        _setOrUpdateMarker(
          id: 'Departure',
          position: LatLng(orderModel.value.vendor!.latitude!, orderModel.value.vendor!.longitude!),
          descriptor: departureIcon,
          rotation: 0.0,
        );
        _setOrUpdateMarker(
          id: 'Destination',
          position: LatLng(orderModel.value.address!.location!.latitude!, orderModel.value.address!.location!.longitude!),
          descriptor: destinationIcon,
          rotation: 0.0,
        );
      }
      if (polylineCoordinates.isNotEmpty) {
        _addPolyLine(polylineCoordinates);
        update();
      }
    }
  }

  // ---------- Google: add / update marker (small helper) ----------
  void _setOrUpdateMarker({required String id, required LatLng position, BitmapDescriptor? descriptor, double rotation = 0.0}) {
    final markerId = MarkerId(id);

    // Create a marker with rotation; set flat: true so icon rotates smoothly
    final marker = Marker(
      markerId: markerId,
      position: position,
      icon: descriptor ?? BitmapDescriptor.defaultMarker,
      rotation: rotation,
      anchor: const Offset(0.5, 0.5),
      flat: true,
      zIndex: 10,
    );

    markers[markerId] = marker;
    update();
  }

  // ---------- Camera utilities ----------
  Future<void> updateCameraLocation() async {
    if (mapController == null) return;
    try {
      await mapController?.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: LatLng(driverUserModel.value.location!.latitude!, driverUserModel.value.location!.longitude!), zoom: 15, bearing: double.parse('${driverUserModel.value.rotation!}')),
        ),
      );
    } catch (_) {}
  }

  Future<void> checkCameraLocation(CameraUpdate cameraUpdate, GoogleMapController mapController) async {
    mapController.animateCamera(cameraUpdate);
    LatLngBounds l1 = await mapController.getVisibleRegion();
    LatLngBounds l2 = await mapController.getVisibleRegion();

    if (l1.southwest.latitude == -90 || l2.southwest.latitude == -90) {
      return checkCameraLocation(cameraUpdate, mapController);
    }
  }

  // ---------- OSM markers ----------
  RxList<flutterMap.Marker> osmMarkers = <flutterMap.Marker>[].obs;

  void setOsmMarkers() {
    osmMarkers.value = [
      flutterMap.Marker(
        point: current.value,
        width: 45,
        height: 45,
        rotate: true,
        child: Transform.rotate(
          angle: (double.tryParse(driverUserModel.value.rotation.toString()) ?? 0.0) * (math.pi / 180),
          child: Image.asset('assets/images/food_delivery.png'),
        ),
      ),
      flutterMap.Marker(
        point: source.value,
        width: 40,
        height: 40,
        child: Image.asset('assets/images/pickup.png'),
      ),
      flutterMap.Marker(
        point: destination.value,
        width: 40,
        height: 40,
        child: Image.asset('assets/images/dropoff.png'),
      ),
    ];
    update();
  }

  // ---------- Interpolation helpers ----------
  LatLng _lerpLatLng(LatLng a, LatLng b, double t) {
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  location.LatLng _lerpOsm(location.LatLng a, location.LatLng b, double t) {
    return location.LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  double _interpolateRotation(double start, double end, double t) {
    double diff = (end - start) % 360;
    if (diff < -180) diff += 360;
    if (diff > 180) diff -= 360;
    return (start + diff * t) % 360;
  }

  double _deg2rad(double deg) => deg * (math.pi / 180);

  double _calculateDistanceMeters(double lat1, double lon1, double lat2, double lon2) {
    const double R = 6371000; // meters
    final double dLat = _deg2rad(lat2 - lat1);
    final double dLon = _deg2rad(lon2 - lon1);
    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) + math.cos(_deg2rad(lat1)) * math.cos(_deg2rad(lat2)) * math.sin(dLon / 2) * math.sin(dLon / 2);
    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return R * c;
  }

  // ---------- Smooth animation for Google Marker ----------
  Future<void> animateDriverMarkerGoogle(
      LatLng newPos, {
        double? newRotation,
        Duration duration = const Duration(milliseconds: 900),
        bool followCamera = true,
      }) async {
    _cancelGoogleAnim();
    final int myKey = ++_googleAnimKey;

    final LatLng from = _oldGooglePos ?? newPos;
    final double startRot = double.tryParse(driverUserModel.value.rotation.toString()) ?? 0.0;
    final double targetRot = newRotation ?? startRot;

    final double distanceMeters = _calculateDistanceMeters(from.latitude, from.longitude, newPos.latitude, newPos.longitude);

    // If movement is extremely small, snap to new position (prevents jitter)
    if (distanceMeters <= snapThresholdMeters) {
      _setOrUpdateMarker(id: 'Driver', position: newPos, descriptor: driverIcon, rotation: targetRot);
      _oldGooglePos = newPos;
      driverUserModel.value.rotation = targetRot;
      if (followCamera && DateTime.now().difference(_lastCameraFollow) > cameraFollowThrottle) {
        _lastCameraFollow = DateTime.now();
        try {
          mapController?.animateCamera(CameraUpdate.newLatLng(newPos));
        } catch (_) {}
      }
      return;
    }

    final int fps = 60;
    final int totalFrames = math.max(1, ((duration.inMilliseconds / (1000 / fps))).round());
    int frame = 0;

    // animation timer
    _googleAnimTimer = Timer.periodic(Duration(milliseconds: (1000 / fps).round()), (timer) {
      if (myKey != _googleAnimKey) {
        timer.cancel();
        return;
      }

      final double tRaw = (frame / totalFrames).clamp(0.0, 1.0);
      final double t = Curves.easeInOut.transform(tRaw);
      final LatLng interpolated = _lerpLatLng(from, newPos, t);
      final double rot = _interpolateRotation(startRot, targetRot, t);

      // update marker with rotation; marker is flat so rotation looks good
      final markerId = MarkerId('Driver');
      final marker = Marker(
        markerId: markerId,
        position: interpolated,
        icon: driverIcon ?? BitmapDescriptor.defaultMarker,
        rotation: rot,
        anchor: const Offset(0.5, 0.5),
        flat: true,
        zIndex: 10,
      );
      markers[markerId] = marker;
      update();

      // throttle camera updates
      if (followCamera && DateTime.now().difference(_lastCameraFollow) > cameraFollowThrottle) {
        _lastCameraFollow = DateTime.now();
        try {
          mapController?.animateCamera(CameraUpdate.newLatLng(interpolated));
        } catch (_) {}
      }

      frame++;
      if (frame > totalFrames) {
        // final snap and finish
        timer.cancel();
        if (myKey == _googleAnimKey) {
          markers[markerId] = Marker(
            markerId: markerId,
            position: newPos,
            icon: driverIcon ?? BitmapDescriptor.defaultMarker,
            rotation: targetRot,
            anchor: const Offset(0.5, 0.5),
            flat: true,
            zIndex: 10,
          );
          _oldGooglePos = newPos;
          driverUserModel.value.rotation = targetRot;
          update();
        }
      }
    });
  }

  void _cancelGoogleAnim() {
    _googleAnimKey++;
    try {
      _googleAnimTimer?.cancel();
    } catch (_) {}
    _googleAnimTimer = null;
  }

  // ---------- Smooth animation for OSM marker ----------
  Future<void> animateDriverMarkerOsm(
      location.LatLng newPos, {
        double? newRotation,
        Duration duration = const Duration(milliseconds: 1000),
        double osmZoom = 14.0,
        bool followCamera = true,
        int cameraUpdateEveryNthFrame = 3,
      }) async {
    _cancelOsmAnim();
    final int myKey = ++_osmAnimKey;

    final location.LatLng from = _oldOsmPos ?? newPos;

    final double startRot = double.tryParse(driverUserModel.value.rotation.toString()) ?? 0.0;
    final double targetRot = newRotation ?? startRot;

    final double distanceMeters = _calculateDistanceMeters(from.latitude, from.longitude, newPos.latitude, newPos.longitude);
    if (distanceMeters <= snapThresholdMeters) {
      current.value = newPos;
      driverUserModel.value.rotation = targetRot;
      setOsmMarkers();

      if (followCamera && DateTime.now().difference(_lastCameraFollow) > cameraFollowThrottle) {
        _lastCameraFollow = DateTime.now();
        try {
          osmMapController.move(newPos, osmZoom);
        } catch (_) {}
      }

      _oldOsmPos = newPos;
      update();
      return;
    }

    final int fps = 60;
    final int totalFrames = math.max(1, ((duration.inMilliseconds / (1000 / fps))).round());
    int frame = 0;

    _osmAnimTimer = Timer.periodic(
      Duration(milliseconds: (1000 / fps).round()),
          (timer) async {
        if (myKey != _osmAnimKey) {
          timer.cancel();
          return;
        }

        final double tRaw = (frame / totalFrames).clamp(0.0, 1.0);
        final double t = Curves.easeInOut.transform(tRaw);

        final location.LatLng interpolated = _lerpOsm(from, newPos, t);
        final double rot = _interpolateRotation(startRot, targetRot, t);

        current.value = interpolated;
        driverUserModel.value.rotation = rot;

        setOsmMarkers();

        // camera update throttling
        if (followCamera && frame % cameraUpdateEveryNthFrame == 0 && DateTime.now().difference(_lastCameraFollow) > cameraFollowThrottle) {
          _lastCameraFollow = DateTime.now();
          try {
            osmMapController.move(interpolated, osmZoom);
          } catch (_) {}
        }

        frame++;
        if (frame > totalFrames) {
          timer.cancel();
          if (myKey == _osmAnimKey) {
            current.value = newPos;
            driverUserModel.value.rotation = targetRot;
            _oldOsmPos = newPos;
            setOsmMarkers();
          }
        }
      },
    );
  }

  void _cancelOsmAnim() {
    _osmAnimKey++;
    try {
      _osmAnimTimer?.cancel();
    } catch (_) {}
    _osmAnimTimer = null;
  }

  // ---------- public wrapper: call this when driver location updates ----------
  Future<void> onDriverLocationUpdate({double? lat, double? lng, double? rotation}) async {
    if (lat == null || lng == null) return;

    final LatLng googlePos = LatLng(lat, lng);
    final location.LatLng osmPos = location.LatLng(lat, lng);

    if (Constant.selectedMapType != 'osm') {
      await animateDriverMarkerGoogle(googlePos, newRotation: rotation ?? (double.tryParse(driverUserModel.value.rotation.toString()) ?? 0.0));
    } else {
      await animateDriverMarkerOsm(osmPos, newRotation: rotation ?? (double.tryParse(driverUserModel.value.rotation.toString()) ?? 0.0));
    }
  }
}
