import 'dart:io';
import 'dart:async';

import 'package:customer/constant/constant.dart';
import 'package:customer/models/order_model.dart';
import 'package:customer/controllers/live_tracking_controller.dart';
import 'package:customer/themes/app_them_data.dart';
import 'package:customer/utils/dark_theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as flutterMap;
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:latlong2/latlong.dart' as location;
import 'package:provider/provider.dart';

class LiveTrackingScreen extends StatefulWidget {
  const LiveTrackingScreen({super.key});

  @override
  State<LiveTrackingScreen> createState() => _LiveTrackingScreenState();
}

class _LiveTrackingScreenState extends State<LiveTrackingScreen>
    with SingleTickerProviderStateMixin {
  static const Color _green = Color(0xFF07852E);
  static const Color _lightGreen = Color(0xFFEAF8ED);

  late final AnimationController _refreshAnimationController;
  Worker? _refreshPulseWorker;

  @override
  void initState() {
    super.initState();
    _refreshAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
  }

  void _listenToRefreshPulse(LiveTrackingController controller) {
    if (_refreshPulseWorker != null) return;
    _refreshPulseWorker = ever<int>(controller.refreshPulse, (_) {
      if (mounted) {
        _refreshAnimationController.forward(from: 0);
      }
    });
  }

  @override
  void dispose() {
    _refreshPulseWorker?.dispose();
    _refreshAnimationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<DarkThemeProvider>(context);
    final dark = theme.getThem();
    return GetX<LiveTrackingController>(
      init: LiveTrackingController(),
      builder: (controller) {
        _listenToRefreshPulse(controller);

        final order = controller.orderModel.value;
        final status = order.status ?? '';
        final isDelivered = status == Constant.orderCompleted;
        final isOnRoad = status == Constant.orderInTransit;
        final vendorName = order.vendor?.title ?? 'Restaurant';
        final driver = order.driver;
        final etaSeconds = controller.estimatedArrivalSeconds;
        final eta = (etaSeconds / 60).ceil();
        final etaText = controller.isLate
            ? 'Late by ${(controller.lateBySeconds / 60).ceil()} min'
            : '${eta} min';

        return Scaffold(
          backgroundColor: dark ? AppThemeData.surfaceDark : const Color(0xFFF7F9F8),
          appBar: AppBar(
            elevation: 0,
            backgroundColor: _green,
            foregroundColor: Colors.white,
            title: const Text('Track Order', style: TextStyle(fontWeight: FontWeight.w700)),
            centerTitle: true,
          ),
          body: controller.isLoading.value
              ? Constant.loader()
              : SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [_green, Color(0xFF16A34A)]),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [BoxShadow(color: _green.withOpacity(.20), blurRadius: 18, offset: const Offset(0, 8))],
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.access_time_rounded, color: Colors.white, size: 34),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(isDelivered ? 'Order delivered' : 'Arriving in approximately',
                                style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w500)),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    isDelivered ? 'Enjoy your meal!' : etaText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 30,
                                      height: 1.1,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                if (!isDelivered)
                                  IconButton(
                                    tooltip: 'Refresh arrival time',
                                    onPressed: controller.refreshTrackingNow,
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                                    icon: RotationTransition(
                                      turns: Tween<double>(begin: 0, end: 1).animate(
                                        CurvedAnimation(
                                          parent: _refreshAnimationController,
                                          curve: Curves.easeInOut,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.refresh_rounded,
                                        color: Colors.white,
                                        size: 25,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.delivery_dining_rounded, color: Colors.white, size: 48),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  height: 300,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: dark ? AppThemeData.grey900 : Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: dark ? AppThemeData.grey800 : const Color(0xFFE8ECE9)),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Constant.selectedMapType == 'osm'
                            ? flutterMap.FlutterMap(
                          mapController: controller.osmMapController,
                          options: flutterMap.MapOptions(
                            initialCenter: location.LatLng(
                              controller.driverUserModel.value.location?.latitude ?? order.vendor?.latitude ?? 22.98,
                              controller.driverUserModel.value.location?.longitude ?? order.vendor?.longitude ?? 88.36,
                            ),
                            initialZoom: 14,
                          ),
                          children: [
                            flutterMap.TileLayer(
                              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: Platform.isAndroid ? 'com.foodies.customer.android' : 'com.foodies.customer.ios',
                            ),
                            if (controller.routePoints.isNotEmpty)
                              flutterMap.PolylineLayer(polylines: [
                                flutterMap.Polyline(points: controller.routePoints, strokeWidth: 5, color: _green),
                              ]),
                            flutterMap.MarkerLayer(markers: controller.osmMarkers),
                          ],
                        )
                            : Obx(() => GoogleMap(
                          padding: const EdgeInsets.only(top: 8),
                          myLocationEnabled: false,
                          myLocationButtonEnabled: false,
                          mapToolbarEnabled: false,
                          zoomControlsEnabled: false,
                          mapType: MapType.normal,
                          polylines: Set<Polyline>.of(controller.polyLines.values),
                          markers: Set<Marker>.of(controller.markers.values),
                          onMapCreated: (mapController) => controller.mapController = mapController,
                          initialCameraPosition: CameraPosition(
                            target: LatLng(
                              controller.driverUserModel.value.location?.latitude ?? order.vendor?.latitude ?? 22.98,
                              controller.driverUserModel.value.location?.longitude ?? order.vendor?.longitude ?? 88.36,
                            ),
                            zoom: 14,
                          ),
                        )),
                      ),
                      Positioned(
                        left: 12,
                        top: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)),
                          child: const Row(children: [
                            Icon(Icons.circle, size: 9, color: _green),
                            SizedBox(width: 6),
                            Text('Live tracking', style: TextStyle(color: Color(0xFF14532D), fontWeight: FontWeight.w700, fontSize: 12)),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _sectionCard(
                  dark: dark,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Order status', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 18),
                      _statusRow(Icons.check_circle, 'Order placed', 'We have received your order', true, true),
                      _statusRow(Icons.soup_kitchen_rounded, 'Preparing your food', 'The restaurant is preparing your meal',
                          status != Constant.orderPlaced && status != Constant.orderRejected, !isOnRoad && !isDelivered),
                      _statusRow(
                        Icons.delivery_dining,
                        'On the way',
                        'Your order is on its way',
                        isOnRoad || isDelivered,
                        isOnRoad || isDelivered,
                      ),
                      _statusRow(Icons.home_rounded, 'Delivered', 'Your order has arrived', isDelivered, isDelivered, true),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _sectionCard(
                  dark: dark,
                  child: Row(
                    children: [
                      Container(
                        width: 54, height: 54,
                        decoration: BoxDecoration(color: _lightGreen, borderRadius: BorderRadius.circular(16)),
                        child: const Icon(Icons.restaurant_rounded, color: _green, size: 30),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(vendorName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(order.vendor?.location ?? 'Restaurant location',
                              maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: dark ? Colors.white60 : Colors.black54, fontSize: 13)),
                        ]),
                      ),
                      if ((order.vendor?.phonenumber ?? '').toString().isNotEmpty)
                        IconButton(
                          tooltip: 'Call restaurant',
                          onPressed: () => Constant.makePhoneCall(order.vendor!.phonenumber.toString()),
                          icon: const Icon(Icons.call_rounded, color: _green),
                          style: IconButton.styleFrom(backgroundColor: _lightGreen),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (driver != null)
                  _sectionCard(
                    dark: dark,
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 27,
                          backgroundColor: _lightGreen,
                          backgroundImage: (driver.profilePictureURL?.isNotEmpty ?? false)
                              ? NetworkImage(driver.profilePictureURL!)
                              : null,
                          child: (driver.profilePictureURL?.isNotEmpty ?? false)
                              ? null
                              : const Icon(Icons.person, color: _green, size: 30),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Delivery partner', style: TextStyle(fontSize: 12, color: Colors.grey)),
                          const SizedBox(height: 3),
                          Text(driver.fullName(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 3),
                          Text(isOnRoad ? 'On the way to you' : 'Assigned to your order',
                              style: const TextStyle(color: _green, fontSize: 12, fontWeight: FontWeight.w600)),
                        ])),
                        if ((driver.phoneNumber ?? '').isNotEmpty)
                          IconButton(
                            onPressed: () => Constant.makePhoneCall(driver.phoneNumber.toString()),
                            icon: const Icon(Icons.call_rounded, color: _green),
                            style: IconButton.styleFrom(backgroundColor: _lightGreen),
                          ),
                      ],
                    ),
                  )
                else
                  _sectionCard(
                    dark: dark,
                    child: const Row(children: [
                      Icon(Icons.person_search_rounded, color: _green, size: 30),
                      SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Finding a delivery partner', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        SizedBox(height: 4),
                        Text('We will show the partner details here once assigned.',
                            style: TextStyle(color: Colors.grey, fontSize: 12)),
                      ])),
                    ]),
                  ),
                const SizedBox(height: 14),
                _sectionCard(
                  dark: dark,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Delivery estimate', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 13),
                    _estimateLine('Food preparation', '${(controller.remainingPreparationSeconds / 60).ceil()} min remaining'),
                    _estimateLine('Additional buffer', '10 min'),
                    _estimateLine('Distance', '${controller.deliveryDistanceKm.toStringAsFixed(1)} km × 2 min'),
                    const Divider(height: 20),
                    _estimateLine('Estimated total', '$eta min', bold: true),
                  ]),
                ),
                const SizedBox(height: 14),
                _billCard(order, dark),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _billCard(OrderModel order, bool dark) {
    double n(dynamic value) => double.tryParse(value?.toString() ?? '0') ?? 0.0;

    final products = order.products ?? [];
    double itemTotal = 0.0;
    for (final item in products) {
      final price = n(item.discountPrice) > 0 ? n(item.discountPrice) : n(item.price);
      final quantity = n(item.quantity);
      itemTotal += (price * quantity) + (n(item.extrasPrice) * quantity);
    }

    final couponDiscount = n(order.discount);
    final specialDiscount = n(order.specialDiscount?['special_discount']);
    final discountTotal = couponDiscount + specialDiscount;
    final discountRatio = itemTotal > 0 && discountTotal > 0 ? discountTotal / itemTotal : 0.0;

    double productTax = 0.0;
    double orderTax = 0.0;
    double deliveryTax = 0.0;
    double packagingTax = 0.0;
    double platformTax = 0.0;

    if (order.taxScope == 'product') {
      for (final item in products) {
        final price = n(item.discountPrice) > 0 ? n(item.discountPrice) : n(item.price);
        final quantity = n(item.quantity);
        final itemAmount = (price * quantity) + (n(item.extrasPrice) * quantity);
        final discountedItemAmount = itemAmount - (itemAmount * discountRatio);
        for (final tax in item.taxSetting ?? []) {
          final value = Constant.calculateTax(amount: discountedItemAmount.toString(), taxModel: tax);
          productTax += tax.type == 'fix' ? value * quantity : value;
        }
      }
    }

    if (order.taxScope == 'order') {
      for (final tax in order.taxSetting ?? []) {
        orderTax += Constant.calculateTax(
          amount: (itemTotal - discountTotal).toString(),
          taxModel: tax,
        );
      }
    }

    final packaging = n(order.vendor?.packagingCharge);
    final delivery = n(order.deliveryCharge);
    final tip = n(order.tipAmount);
    final platform = n(order.platformFee);

    if (order.takeAway != true && order.vendor?.isSelfDelivery != true) {
      for (final tax in order.driverDeliveryTax ?? []) {
        deliveryTax += Constant.calculateTax(amount: delivery.toString(), taxModel: tax);
      }
    }
    if (packaging > 0) {
      for (final tax in order.packagingTax ?? []) {
        packagingTax += Constant.calculateTax(amount: packaging.toString(), taxModel: tax);
      }
    }
    if (platform > 0) {
      for (final tax in order.platformTax ?? []) {
        platformTax += Constant.calculateTax(amount: platform.toString(), taxModel: tax);
      }
    }

    final taxTotal = productTax + orderTax + deliveryTax + packagingTax + platformTax;
    final grandTotal = (itemTotal - discountTotal) +
        taxTotal +
        (order.isFreeDelivery == false ? delivery + tip : 0.0) +
        packaging +
        platform;

    final rows = <Widget>[
      _billLine('Item total', itemTotal),
      if (couponDiscount > 0) _billLine('Coupon discount', -couponDiscount, isDiscount: true),
      if (specialDiscount > 0) _billLine('Special discount', -specialDiscount, isDiscount: true),
      if (packaging > 0) _billLine('Packaging charge', packaging),
      if (order.takeAway != true)
        _billLine('Delivery fee', order.isFreeDelivery == true ? 0 : delivery,
            trailingText: order.isFreeDelivery == true ? 'FREE' : null),
      if (tip > 0 && order.isFreeDelivery == false) _billLine('Delivery tip', tip),
      if (platform > 0) _billLine('Platform fee', platform),
      _billLine('Tax amount', taxTotal),
    ];

    return _sectionCard(
      dark: dark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Bill details', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          ...rows,
          const Divider(height: 22),
          Row(
            children: [
              const Expanded(child: Text('Grand Total', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              Text(
                Constant.amountShow(amount: grandTotal.toStringAsFixed(2)),
                style: const TextStyle(color: _green, fontSize: 18, fontWeight: FontWeight.w900),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static Widget _billLine(String title, double amount, {bool isDiscount = false, String? trailingText}) {
    final value = trailingText ?? Constant.amountShow(amount: amount.abs().toStringAsFixed(2));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 13, color: Colors.grey))),
          Text(
            isDiscount ? '- $value' : value,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: isDiscount ? Colors.redAccent : null),
          ),
        ],
      ),
    );
  }

  static Widget _sectionCard({required bool dark, required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: dark ? AppThemeData.grey900 : Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: dark ? AppThemeData.grey800 : const Color(0xFFE9EEEA)),
      boxShadow: dark ? null : [BoxShadow(color: Colors.black.withOpacity(.035), blurRadius: 12, offset: const Offset(0, 4))],
    ),
    child: DefaultTextStyle(style: TextStyle(color: dark ? Colors.white : const Color(0xFF17211A)), child: child),
  );

  static Widget _statusRow(IconData icon, String title, String subtitle, bool done, [bool active = false, bool last = false]) {
    final color = done ? _green : Colors.grey.shade400;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 34,
          child: Column(children: [
            Container(
              width: 30, height: 30,
              decoration: BoxDecoration(color: done ? _lightGreen : const Color(0xFFF1F3F2), shape: BoxShape.circle),
              child: Icon(icon, size: 17, color: color),
            ),
            if (!last) Expanded(child: Container(width: 2, height: 28, color: done ? _green.withOpacity(.35) : Colors.grey.shade300)),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(child: Padding(
          padding: const EdgeInsets.only(bottom: 18, top: 2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: active ? _green : null, fontSize: 14)),
            const SizedBox(height: 3),
            Text(subtitle, style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ]),
        )),
        if (done) const Icon(Icons.check_circle, color: _green, size: 18),
      ]),
    );
  }

  static Widget _estimateLine(String title, String value, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(children: [
      Expanded(child: Text(title, style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
      Text(value, style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: bold ? _green : null)),
    ]),
  );
}
