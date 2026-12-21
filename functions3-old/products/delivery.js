const { onDocumentWritten } = require('firebase-functions/v2/firestore');
const admin = require ("firebase-admin");
const { getFirestore } = require('firebase-admin/firestore');

// Database for the data below and for the trigger, from FIRESTORE_DB in functions/.env.
// The env var covers the running function; the file is read as well because the CLI builds
// the trigger by reading this file, with no env vars set.
function firestoreDatabase() {
    if (process.env.FIRESTORE_DB) {
        return process.env.FIRESTORE_DB;
    }
    try {
        const envFile = require('path').join(__dirname, '..', '.env');
        const match = require('fs').readFileSync(envFile, 'utf8').match(/^[ \t]*FIRESTORE_DB[ \t]*=[ \t]*(.*)$/m);
        if (match) {
            const value = match[1].trim().replace(/^["']|["']$/g, '');
            if (value) {
                return value;
            }
        }
    } catch (e) {
        // no .env file: use the default database
    }
    return '(default)';
}
const DB_ID = firestoreDatabase();
const firestore = getFirestore(DB_ID);

/*
** Dispatch orders to vendors and drivers.
** Mode comes from settings/DriverNearBy.orderAssignmentType:
**   'sequential'   - one driver at a time, next driver after driverOrderAcceptRejectDuration
**   'broadcasting' - all nearby drivers at once, first to accept gets the order
*/
exports.dispatch = onDocumentWritten({ document: "restaurant_orders/{orderID}", database: DB_ID }, async (event) => {

    // 2nd-gen event, same before/after snapshots as before
    const change = event.data;

    const orderData = change.after.data();
    const beforeData = change.before.data();
    if (beforeData && orderData) {
        const keysChanged = Object.keys(orderData).filter(
            key => JSON.stringify(orderData[key]) !== JSON.stringify(beforeData[key])
        );

        // If only orderAutoCancelAt changed, return early
        if (keysChanged.length === 1 && keysChanged.includes('orderAutoCancelAt')) {
            console.log("orderAutoCancelAt update detected, skipping dispatch logic.");
            return null;
        }
    }
    if (!orderData) {
        console.log("No order data");
        return;
    }

    if (orderData.status === "Order Cancelled") {
        console.log("Order #" + change.after.ref.id + " was cancelled.")
        return null
    }

    if (orderData.status === "Order Placed") {
        // this is a new order, so we need to send it to the vendor for approval
        console.log("Order #" + change.after.ref.id + " was sent to vendor for approval.")
        return null
    }

    if (orderData.takeAway === true) {
        // this is a new order, so we need to send it to the vendor for approval
        console.log("Order #" + change.after.ref.id + " was sent as takeAway to vendor for approval.")
        return null
    }

   if (orderData.status === "Order Accepted" || orderData.status === "Driver Rejected") {
        // Manual mode: leave the order unassigned for the admin to assign from the Orders page.
        // This guard applies to both sequential and broadcasting dispatch modes.
        const assignmentSettings = await getDriverNearByData();
        if (assignmentSettings && assignmentSettings.manualRiderAssignment === true) {
            console.log("Manual rider assignment is enabled. Automatic dispatch skipped for order #" + change.after.ref.id);
            return null;
        }

        // the vendor accepted the order, so we need to find an available driver
        console.log("Finding a driver for order #" + change.after.ref.id)

        // the order is on offer again, so nobody holds it
        await clearClaim(change.after.ref.id);

        const rejectedByDrivers = orderData.rejectedByDrivers ? orderData.rejectedByDrivers : []

        var orderId = change.after.ref.id;
        var driverNearByData = await getDriverNearByData();
        var minimumDepositToRideAccept = 0;
        var orderAcceptRejectDuration = 0;
        var orderAutoCancelDuration = 0;
        var kDistanceRadiusForDispatch = 50;
        var singleOrderReceive = false;
        var orderAssignmentType = 'sequential';

        var zone_id = null;
        if(orderData.address.location.longitude && orderData.address.location.latitude){
            zone_id = await getUserZoneId(orderData.address.location.longitude,orderData.address.location.latitude);
            console.log('Zone id by address',zone_id);
        }

        if(driverNearByData !== undefined){
            if(driverNearByData.minimumDepositToRideAccept !== undefined){
                minimumDepositToRideAccept = parseInt(driverNearByData.minimumDepositToRideAccept);
            }
            if(driverNearByData.driverOrderAcceptRejectDuration !== undefined){
                 orderAcceptRejectDuration = parseInt(driverNearByData.driverOrderAcceptRejectDuration);
            }
            if(driverNearByData.orderAutoCancelDuration !== undefined){
                 orderAutoCancelDuration = parseInt(driverNearByData.orderAutoCancelDuration);
            }
            if(driverNearByData.driverRadios !== undefined){
                 kDistanceRadiusForDispatch = parseInt(driverNearByData.driverRadios);
            }
            if(driverNearByData.distanceType !== undefined){

                if(driverNearByData.distanceType==='miles'){
                    kDistanceRadiusForDispatch = parseInt(driverNearByData.driverRadios * 1.60934);
                }

            }

            if(driverNearByData.singleOrderReceive !== undefined){
                 singleOrderReceive = driverNearByData.singleOrderReceive;
            }
            if(driverNearByData.orderAssignmentType === 'broadcasting'){
                 orderAssignmentType = 'broadcasting';
            }
        }

        console.log('minimumDepositToRideAccept',minimumDepositToRideAccept);
        console.log('orderAcceptRejectDuration',orderAcceptRejectDuration);
        console.log('orderAssignmentType',orderAssignmentType);

        if (orderAssignmentType === 'broadcasting') {
            return broadcastDispatch(change, orderData, orderId, {
                rejectedByDrivers: rejectedByDrivers,
                minimumDepositToRideAccept: minimumDepositToRideAccept,
                orderAcceptRejectDuration: orderAcceptRejectDuration,
                orderAutoCancelDuration: orderAutoCancelDuration,
                kDistanceRadiusForDispatch: kDistanceRadiusForDispatch,
                singleOrderReceive: singleOrderReceive,
                zone_id: zone_id
            });
        }

        // ── Sequential assignment (the original flow, unchanged) ──────────────
        // change.after.ref.set({ status: "Pending Driver" }, {merge: true})
        return firestore
            .collection("users")
            .where('role', '==', "driver")
            .where('isActive', '==', true)
            .where('wallet_amount', '>=', minimumDepositToRideAccept)
            .get()
            .then(snapshot => {
                var found = false
               for (const doc of snapshot.docs) {
                    if (!found) {
                        // We simply assign the first available driver who's within a reasonable distance from the vendor and who did not reject the order and who is not delivering already
                        const driver = doc.data();
                         if (driver.hasOwnProperty('vendorID') && driver.vendorID !== null && driver.vendorID !== '') {
                            continue
                        }
                        if(driver.hasOwnProperty('fcmToken') && driver.fcmToken !==null && driver.fcmToken !== ''){
                            console.log(driver)

                            if (driver.hasOwnProperty('zoneId') && zone_id !== null && driver.zoneId !== zone_id) {
                                // We did not find an available driver in the zone
                                console.log("Could not find an available driver in the zone #"+zone_id+ "for order #" + change.after.ref.id)
                                return null
                            }

                            if (driver.location && rejectedByDrivers.indexOf(driver.id) === -1) {
                                const vendor = orderData.vendor
                                if (vendor) {
                                    const distance = distanceRadius(driver.location.latitude, driver.location.longitude, vendor.latitude, vendor.longitude)
                                    console.log("Driver (" + driver.email + " Location: ")
                                    console.log(driver.location)
                                    console.log("Vendor Location: lat " + vendor.latitude + " long" + vendor.longitude)
                                    console.log(distance)
                                    if (distance < kDistanceRadiusForDispatch) {

                                        // Skip driver if single order is enabled and driver already has an order
                                        if (singleOrderReceive === true) {
                                            const hasPendingOrder = Array.isArray(driver.orderRequestData) && driver.orderRequestData.length > 0;
                                            const hasAcceptedOrder = Array.isArray(driver.inProgressOrderID) && driver.inProgressOrderID.length > 0;
                                            if (hasPendingOrder || hasAcceptedOrder) {
                                                // Driver busy → order stays queued
                                                console.log("Driver busy, skipping (queued):", driver.id);
                                                continue; // ✅ correct
                                            }
                                        }

                                        found = true

                                        //set data for notification
                                        var time = Math.floor(orderAcceptRejectDuration / 60) + ":" + (orderAcceptRejectDuration % 60 ? orderAcceptRejectDuration % 60 : '00');
var message = {
  notification: {
    title: 'New order received',
    body: 'You have a new order, please accept the order in '+time+' mins'
  },
  data: {
    type: 'new_order',
    orderId: change.after.ref.id
  },
  token: driver.fcmToken
};                                        
                                        //send notification to driver
                                        admin.messaging().send(message).then((response) => {
                                            console.log('Notification Success:',response);
                                            return null
                                        }).catch((error) => {
                                            console.log('Notification Error:',error);
                                        });

                                        // We update the order status
                                        change.after.ref.set({ status: "Driver Pending" }, {merge: true})
                                        .then(async function (result) {
                                            // After update the order status get new updated status
                                            firestore.collection("restaurant_orders").doc(orderId).get().then((querySnapshot) => {
                                                var newOrderData = querySnapshot.data();
                                                // Check if driver is accepting the order within defined time or not
                                                if(orderAcceptRejectDuration > 0 && newOrderData.status === "Driver Pending"){
                                                    setTimeout(function(){
                                                        // Re-check order status after time limit exceed before find out other driver
                                                        firestore.collection("restaurant_orders").doc(orderId).get().then((querySnapshot) => {
                                                            var newOrderData2 = querySnapshot.data();
                                                            // If order status is driver pending then and only we will find new driver and current driver will add to rejected list
                                                            if(newOrderData2.status === "Driver Pending"){
                                                                // We changed the ordering method to assign multiple orders to single driver so now find orderRequestData for current driver
                                                                firestore.collection("users").doc(driver.id).get().then((querySnapshot) => {
                                                                    var driverData = querySnapshot.data();
                                                                    //Now remove current orderId from all assigned order to this driver because they have not accepted current order in time
                                                                    if(driverData.orderRequestData !== undefined){
                                                                        const newOrderRequestData = driverData.orderRequestData.filter(function (oid) {
                                                                            return oid !== orderId;
                                                                        });
                                                                        //Now update new orderRequestData after removing current order
                                                                        firestore.collection('users').doc(driver.id).update({
                                                                            'orderRequestData': newOrderRequestData,
                                                                        });
                                                                    }
                                                                    // Current driver is adding to rejected list so they will not receive order again and update status to find new driver
                                                                    rejectedByDrivers.push(driver.id);
                                                                    firestore.collection('restaurant_orders').doc(orderId).update({
                                                                        'status': 'Order Accepted',
                                                                        'rejectedByDrivers': rejectedByDrivers
                                                                    })
                                                                    console.log("Order not accepted by driver #" + driver.id + " for order #" + orderId + " within " + orderAcceptRejectDuration + " seconds, searching for next driver.")
                                                                    return null
                                                                }).catch(error => {
                                                                    console.log(error)
                                                                })
                                                            }
                                                            return null
                                                        })
                                                        .catch(error => {
                                                            console.log(error)
                                                        })
                                                    },orderAcceptRejectDuration*1000);
                                                }
                                                return null
                                            })
                                            .catch(error => {
                                                console.log(error)
                                            })
                                            return null
                                        })
                                        .catch(error => {
                                            console.log(error)
                                        })
                                        // We changed the ordering method to assign multiple orders to single driver
                                        // We send the order to the driver, by appending orderRequestData to the driver's user model in the users table
                                        var orderRequestData = [];
                                        if(driver.orderRequestData !== undefined){
                                            if(singleOrderReceive === false){
                                                if(driver.orderRequestData.length === 0){
                                                    orderRequestData.push(orderId);
                                                }else{
                                                    if(driver.orderRequestData.indexOf(orderId) === -1) {
                                                        driver.orderRequestData.push(orderId);
                                                    }
                                                    orderRequestData = driver.orderRequestData;
                                                }
                                            }else{
                                                orderRequestData.push(orderId);
                                            }
                                        }else{
                                            orderRequestData.push(orderId);
                                        }
                                        firestore.collection('users').doc(driver.id).update({
                                            orderRequestData: orderRequestData,
                                        });

                                        console.log("Order sent to driver #" + driver.id + " for order #" + change.after.ref.id + " with distance at " + distance)
                                    }
                                }
                            }
                        }
                    }
                }
                if (!found) {
                    // We did not find an available driver
                    const currentTime = new Date();
                    const futureTime = new Date(currentTime.getTime() + orderAutoCancelDuration * 60 * 1000);
                    const firebaseTimestamp = admin.firestore.Timestamp.fromDate(futureTime);
                    firestore.collection('restaurant_orders').doc(orderId).update({orderAutoCancelAt: firebaseTimestamp})
                    console.log("Could not find an available driver for order #" + change.after.ref.id)
                }
                return null
            })
            .catch(error => {
                console.log(error)
            })
    }

    // Put back on offer from outside the dispatch flow (an admin assigned it again), so the
    // driver who accepted before does not hold it any more. A broadcast write carries the
    // driver list, which is how it is told apart from an admin one.
    if (orderData.status === "Driver Pending" && !Array.isArray(orderData.broadcastedDrivers)) {
        await clearClaim(change.after.ref.id);
        return null
    }

    if (orderData.status === "Driver Accepted") {
        const acceptedOrderId = change.after.ref.id;

        // Two drivers can accept at the same moment: both writes go through and both apps show
        // the order. The first driver recorded in acceptedDriverID keeps it, the other is undone.
        const claimant = driverIdOf(orderData);
        if (claimant) {
            const winner = await claimOrder(acceptedOrderId, claimant);
            if (winner !== claimant) {
                await undoLateAccept(change, beforeData, winner, claimant, acceptedOrderId);
                return null
            }
        }

        // Vendor accepted, driver accepted. In broadcasting mode the same order sits in several
        // drivers' request lists — the driver who won takes it, so pull it back from everyone else.
        await removeOrderFromOtherDrivers(acceptedOrderId, orderData);
        await dispatchDoc(acceptedOrderId, 'broadcast').delete();
        // Then we update the delivery status
        change.after.ref.set({ status: "Order Shipped", broadcastedDrivers: [] }, {merge: true})
        console.log("Order #" + acceptedOrderId + " was shipped")
        return null
    }
    return null
});

/*
** Broadcasting assignment: offer the order to every eligible nearby driver at once.
** Eligibility is exactly the sequential rules: active driver with wallet balance,
** not an in-restaurant driver (vendorID), has an fcmToken, matches the customer's
** zone, within the dispatch radius, has not rejected this order, and — when
** "single order" is on — is not already holding or delivering an order.
*/
async function broadcastDispatch(change, orderData, orderId, params) {
    const rejectedByDrivers = params.rejectedByDrivers;
    const alreadyNotified = await notifiedDrivers(orderId);

    const snapshot = await firestore
        .collection("users")
        .where('role', '==', "driver")
        .where('isActive', '==', true)
        .where('wallet_amount', '>=', params.minimumDepositToRideAccept)
        .get();

    var eligibleDrivers = [];
    for (const doc of snapshot.docs) {
        const driver = doc.data();
        if (driver.hasOwnProperty('vendorID') && driver.vendorID !== null && driver.vendorID !== '') {
            continue;
        }
        if (!driver.hasOwnProperty('fcmToken') || driver.fcmToken === null || driver.fcmToken === '') {
            continue;
        }
        if (driver.hasOwnProperty('zoneId') && params.zone_id !== null && driver.zoneId !== params.zone_id) {
            continue;
        }
        if (!driver.location || rejectedByDrivers.indexOf(driver.id) !== -1) {
            continue;
        }
        const vendor = orderData.vendor;
        if (!vendor) {
            continue;
        }
        const distance = distanceRadius(driver.location.latitude, driver.location.longitude, vendor.latitude, vendor.longitude);
        if (distance >= params.kDistanceRadiusForDispatch) {
            continue;
        }
        if (params.singleOrderReceive === true) {
            const hasPendingOrder = Array.isArray(driver.orderRequestData) && driver.orderRequestData.length > 0;
            const hasAcceptedOrder = Array.isArray(driver.inProgressOrderID) && driver.inProgressOrderID.length > 0;
            // an existing broadcast of this same order does not make the driver "busy"
            const onlyThisOrder = Array.isArray(driver.orderRequestData) && driver.orderRequestData.length === 1 && driver.orderRequestData[0] === orderId;
            if ((hasPendingOrder && !onlyThisOrder) || hasAcceptedOrder) {
                console.log("Driver busy, skipping (broadcast):", driver.id);
                continue;
            }
        }
        eligibleDrivers.push(driver);
    }

    if (eligibleDrivers.length === 0) {
        // We did not find any available driver — same auto-cancel handling as sequential
        const currentTime = new Date();
        const futureTime = new Date(currentTime.getTime() + params.orderAutoCancelDuration * 60 * 1000);
        const firebaseTimestamp = admin.firestore.Timestamp.fromDate(futureTime);
        await firestore.collection('restaurant_orders').doc(orderId).update({ orderAutoCancelAt: firebaseTimestamp });
        console.log("Could not find any available driver to broadcast order #" + orderId);
        return null;
    }

    // Status first, so every driver races against "Driver Pending"; broadcastedDrivers
    // records who holds the request so the timeout and the winner cleanup know who to clear.
    var broadcastedDrivers = alreadyNotified.slice();
    eligibleDrivers.forEach(function (driver) {
        if (broadcastedDrivers.indexOf(driver.id) === -1) broadcastedDrivers.push(driver.id);
    });
    await rememberNotified(orderId, broadcastedDrivers);
    await change.after.ref.set({ status: "Driver Pending", broadcastedDrivers: broadcastedDrivers }, { merge: true });

    var time = Math.floor(params.orderAcceptRejectDuration / 60) + ":" + (params.orderAcceptRejectDuration % 60 ? params.orderAcceptRejectDuration % 60 : '00');
    for (const driver of eligibleDrivers) {
        // the order joins the driver's request list (never duplicated)
        var orderRequestData = Array.isArray(driver.orderRequestData) ? driver.orderRequestData.slice() : [];
        if (orderRequestData.indexOf(orderId) === -1) {
            orderRequestData.push(orderId);
        }
        await firestore.collection('users').doc(driver.id).update({ orderRequestData: orderRequestData });

        // notify once per driver — a re-broadcast (after a rejection) only pings the new ones
        if (alreadyNotified.indexOf(driver.id) === -1) {
            var message = {
                notification: {
                    title: 'New order received',
                    body: 'You have a new order, please accept the order in ' + time + ' mins'
                },
                token: driver.fcmToken
            };
            admin.messaging().send(message).then(function (response) {
                console.log('Notification Success:', response);
                return null;
            }).catch(function (error) {
                console.log('Notification Error:', error);
            });
        }
        console.log("Order broadcast to driver #" + driver.id + " for order #" + orderId);
    }

    // Nobody accepted in time: pull the request back from every broadcast driver, put them all
    // on the rejected list, and set the order back to "Order Accepted" so dispatch runs again
    // (drivers who have come online since get their chance; none left → auto-cancel kicks in).
    if (params.orderAcceptRejectDuration > 0) {
        setTimeout(async function () {
            try {
                const orderSnap = await firestore.collection("restaurant_orders").doc(orderId).get();
                const currentOrder = orderSnap.data();
                if (!currentOrder || currentOrder.status !== "Driver Pending") {
                    return;
                }
                // asked of the drivers, because the order document loses the list
                const holderSnap = await firestore.collection('users').where('orderRequestData', 'array-contains', orderId).get();
                const holders = holderSnap.docs.map(function (doc) { return doc.id; });
                const rejected = Array.isArray(currentOrder.rejectedByDrivers) ? currentOrder.rejectedByDrivers : [];
                for (const driverId of holders) {
                    await removeOrderRequest(driverId, orderId);
                    if (rejected.indexOf(driverId) === -1) rejected.push(driverId);
                }
                await dispatchDoc(orderId, 'broadcast').delete();
                await firestore.collection('restaurant_orders').doc(orderId).update({
                    'status': 'Order Accepted',
                    'rejectedByDrivers': rejected,
                    'broadcastedDrivers': []
                });
                console.log("Broadcast for order #" + orderId + " not accepted by any driver within " + params.orderAcceptRejectDuration + " seconds, re-dispatching.");
            } catch (error) {
                console.log(error);
            }
        }, params.orderAcceptRejectDuration * 1000);
    }
    return null;
}

// The winning driver keeps the order; every other driver still holding the request loses it.
// In sequential mode only the winner ever holds it, so this is a no-op there.
async function removeOrderFromOtherDrivers(orderId, orderData) {
    try {
        var winnerId = '';
        if (orderData.driverID !== undefined && orderData.driverID !== null && orderData.driverID !== '') {
            winnerId = orderData.driverID;
        } else if (orderData.driver && orderData.driver.id) {
            winnerId = orderData.driver.id;
        }
        const snapshot = await firestore
            .collection('users')
            .where('orderRequestData', 'array-contains', orderId)
            .get();
        for (const doc of snapshot.docs) {
            if (doc.id === winnerId) {
                continue;
            }
            await removeOrderRequest(doc.id, orderId);
            console.log("Removed order #" + orderId + " from driver #" + doc.id + " (accepted by #" + winnerId + ")");
        }
    } catch (error) {
        console.log(error);
    }
}

// The driver a write claims the order for.
function driverIdOf(data) {
    if (!data) {
        return '';
    }
    if (data.driverID !== undefined && data.driverID !== null && data.driverID !== '') {
        return data.driverID;
    }
    if (data.driver && data.driver.id) {
        return data.driver.id;
    }
    return '';
}

// Dispatch bookkeeping lives under the order, not in it: the apps save the order document in
// full and any field the function adds there is dropped on their next save.
function dispatchDoc(orderId, name) {
    return firestore.collection('restaurant_orders').doc(orderId).collection('dispatch').doc(name);
}

// Records the first driver to accept and returns whoever holds the order. A transaction, so
// two accepts arriving together cannot both win.
async function claimOrder(orderId, claimant) {
    const ref = dispatchDoc(orderId, 'claim');
    return firestore.runTransaction(async function (tx) {
        const snap = await tx.get(ref);
        const data = snap.exists ? snap.data() : null;
        if (data && data.driverID) {
            return data.driverID;
        }
        tx.set(ref, { driverID: claimant, at: admin.firestore.Timestamp.now() });
        return claimant;
    });
}

async function clearClaim(orderId) {
    await dispatchDoc(orderId, 'claim').delete();
}

// Drivers already told about this order, so a re-broadcast only pings the new ones.
async function notifiedDrivers(orderId) {
    const snap = await dispatchDoc(orderId, 'broadcast').get();
    const data = snap.exists ? snap.data() : null;
    return data && Array.isArray(data.drivers) ? data.drivers : [];
}

async function rememberNotified(orderId, drivers) {
    await dispatchDoc(orderId, 'broadcast').set({ drivers: drivers });
}

// A second driver accepted an order that was already taken: the order goes back to the driver
// who won it and off the late driver, who is told it has gone.
async function undoLateAccept(change, beforeData, winnerId, lateDriverId, orderId) {
    var winnerData = null;
    if (driverIdOf(beforeData) === winnerId && beforeData.driver) {
        winnerData = beforeData.driver;
    } else {
        const winnerSnap = await firestore.collection('users').doc(winnerId).get();
        winnerData = winnerSnap.data() || null;
    }
    var restore = { driverID: winnerId };
    if (winnerData) {
        restore.driver = winnerData;
    }
    await change.after.ref.set(restore, { merge: true });

    await removeOrderRequest(lateDriverId, orderId);
    await removeInProgressOrder(lateDriverId, orderId);

    const lateSnap = await firestore.collection('users').doc(lateDriverId).get();
    const lateDriver = lateSnap.data();
    if (lateDriver && lateDriver.fcmToken) {
        admin.messaging().send({
            notification: {
                title: 'Order already taken',
                body: 'Another driver accepted this order first.'
            },
            token: lateDriver.fcmToken
        }).catch(function (error) {
            console.log('Notification Error:', error);
        });
    }
    console.log("Order #" + orderId + " stays with driver #" + winnerId + ", late accept by #" + lateDriverId + " undone");
}

async function removeInProgressOrder(driverId, orderId) {
    const snap = await firestore.collection("users").doc(driverId).get();
    const driverData = snap.data();
    if (driverData && Array.isArray(driverData.inProgressOrderID)) {
        const remaining = driverData.inProgressOrderID.filter(function (oid) {
            return oid !== orderId;
        });
        await firestore.collection('users').doc(driverId).update({
            'inProgressOrderID': remaining,
        });
    }
}

async function removeOrderRequest(driverId, orderId) {
    const snap = await firestore.collection("users").doc(driverId).get();
    const driverData = snap.data();
    if (driverData && driverData.orderRequestData !== undefined) {
        const newOrderRequestData = driverData.orderRequestData.filter(function (oid) {
            return oid !== orderId;
        });
        await firestore.collection('users').doc(driverId).update({
            'orderRequestData': newOrderRequestData,
        });
    }
}

const distanceRadius = (lat1, lon1, lat2, lon2) => {
	if ((lat1 === lat2) && (lon1 === lon2)) {
		return 0;
	}
	else {
		var radlat1 = Math.PI * lat1/180;
		var radlat2 = Math.PI * lat2/180;
		var theta = lon1-lon2;
		var radtheta = Math.PI * theta/180;
		var dist = Math.sin(radlat1) * Math.sin(radlat2) + Math.cos(radlat1) * Math.cos(radlat2) * Math.cos(radtheta);
		if (dist > 1) {
			dist = 1;
		}
		dist = Math.acos(dist);
		dist = dist * 180/Math.PI;
		dist = dist * 60 * 1.1515;
        dist = dist * 1.60934; // Convert to kilometers

		return dist;
	}
}

async function getDriverNearByData(){
    var snapshot =  await firestore.collection("settings").doc('DriverNearBy').get();
    return snapshot.data();
}

async function getUserZoneId(address_lng,address_lat){
    var zone_id = null;
    var zone_list = [];
    var snapshots = await firestore.collection('zone').where("publish","==",true).get();
    if(snapshots.docs.length > 0){
        snapshots.docs.forEach((snapshot) => {
            var zone_data = snapshot.data();
            zone_list.push(zone_data);
        });
    }
    if(zone_list.length > 0){
        for (var i = 0; i < zone_list.length; i++) {
            var zone = zone_list[i];
            var vertices_x = [];
            var vertices_y = [];
            for (var j = 0; j < zone.area.length; j++) {
                var geopoint = zone.area[j];
                vertices_x.push(geopoint.longitude);
                vertices_y.push(geopoint.latitude);
            }
            var points_polygon = (vertices_x.length)-1;
            if(is_in_polygon(points_polygon, vertices_x, vertices_y, address_lng, address_lat)){
                zone_id = zone.id;
                console.log("Matched zone id by address",zone_id);
                break;
            }
        }
    }
    return zone_id;
}

function is_in_polygon($points_polygon, $vertices_x, $vertices_y, $longitude_x, $latitude_y){
    var $i = 0, $j = 0, $c = 0, $point = 0;
    for ($i = 0, $j = $points_polygon ; $i < $points_polygon; $j = $i++) {
        $point = $i;
        if( $point === $points_polygon )
            $point = 0;
        if ( (($vertices_y[$point]  >  $latitude_y !== ($vertices_y[$j] > $latitude_y)) && ($longitude_x < ($vertices_x[$j] - $vertices_x[$point]) * ($latitude_y - $vertices_y[$point]) / ($vertices_y[$j] - $vertices_y[$point]) + $vertices_x[$point]) ) )
            $c = !$c;
    }
    return $c;
}
