"use strict";
// Order / rider alert triggers, merged unchanged (logic and payloads) from the old functions2/index.js.
// Only the firebase-admin calls were switched to the modular API (firebase-admin v14).

const { getFirestore } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { onDocumentWritten } = require("firebase-functions/v2/firestore");

const db = getFirestore();

/**
 * Sends one data message to a list of FCM registration tokens.
 * @param {Array<string>} tokens FCM registration tokens.
 * @param {Object} data FCM data payload. All values must be strings.
 */
async function sendToTokens(tokens, data) {
  const validTokens = [...new Set(tokens.filter(
      (token) => typeof token === "string" && token.length > 0,
  ))];
  if (validTokens.length === 0) {
    console.log("Biljos alert skipped: no valid FCM tokens.", data);
    return;
  }

  for (let i = 0; i < validTokens.length; i += 500) {
    const batch = validTokens.slice(i, i + 500);
    const response = await getMessaging().sendEachForMulticast({
      tokens: batch,
      data,
      android: {
        priority: "high",
        ttl: 60 * 60 * 1000,
      },
    });

    console.log(
        "Biljos alert sent:",
        data.role || "vendor",
        data.action,
        "success:",
        response.successCount,
        "failed:",
        response.failureCount,
    );

    response.responses.forEach((result, index) => {
      if (!result.success) {
        console.error(
            "Biljos FCM token send failed:",
            result.error && result.error.code,
            "token index:",
            index,
        );
      }
    });
  }
}

/**
 * Restaurant alert supports BOTH token formats:
 * 1) Legacy Restaurant Alert App: users.orderAlertFcmToken
 * 2) New Alert App: order_alert_tokens.token
 *
 * The restaurant token query does not require a role field, matching older
 * Alert App token documents. The outgoing payload matches the legacy format.
 * @param {string} vendorID Restaurant vendor ID.
 */
async function sendRestaurantAlert(vendorID) {
  if (!vendorID) return;

  const pendingSnapshot = await db.collection("restaurant_orders")
      .where("vendorID", "==", vendorID)
      .where("status", "==", "Order Placed")
      .get();

  const tokens = [];

  // Legacy token storage used by already-installed Restaurant Alert Apps.
  const legacyUsersSnapshot = await db.collection("users")
      .where("vendorID", "==", vendorID)
      .get();

  legacyUsersSnapshot.forEach((doc) => {
    const user = doc.data() || {};
    if (
      user.active === true &&
      user.role === "vendor" &&
      typeof user.orderAlertFcmToken === "string" &&
      user.orderAlertFcmToken.length > 0
    ) {
      tokens.push(user.orderAlertFcmToken);
    }
  });

  // New token storage used by the new Biljos Order Alert App.
  const newTokenSnapshot = await db.collection("order_alert_tokens")
      .where("vendorID", "==", vendorID)
      .get();

  newTokenSnapshot.forEach((doc) => {
    const tokenData = doc.data() || {};
    const token = tokenData.token;
    if (typeof token === "string" && token.length > 0) {
      tokens.push(token);
    }
  });

  // sendToTokens removes duplicates and keeps the existing payload contract.
  // Keep the exact legacy Restaurant Alert data payload.
  // Do not add a role field: older app versions expect the legacy
  // action, pendingCount, and vendorID fields.
  await sendToTokens(tokens, {
    action: pendingSnapshot.size > 0 ? "start_alarm" : "stop_alarm",
    pendingCount: String(pendingSnapshot.size),
    vendorID: String(vendorID),
  });

  console.log(
      "Biljos restaurant alert token sources:",
      vendorID,
      "legacy users + new order_alert_tokens",
      "raw token count:",
      tokens.length,
  );
}

/**
 * Gets pending request IDs from users/{driverUID}.orderRequestData.
 * @param {Object|null} userData User document data.
 * @return {Array<string>} Pending order IDs.
 */
function getOrderRequestIds(userData) {
  if (!userData || !Array.isArray(userData.orderRequestData)) {
    return [];
  }
  return userData.orderRequestData
      .filter((id) => typeof id === "string" && id.trim().length > 0);
}

/**
 * Sends rider alarm state using the driver's own users document.
 * Rider token storage and payload are intentionally unchanged.
 * @param {string} driverUID Driver user ID.
 * @param {Object|null} userData Driver user document data.
 */
async function sendRiderRequestAlert(driverUID, userData) {
  if (!driverUID) return;

  const tokenDoc = await db.collection("order_alert_tokens")
      .doc(driverUID).get();
  const tokenData = tokenDoc.exists ? tokenDoc.data() : {};

  const tokens = tokenData &&
    tokenData.role === "driver" &&
    typeof tokenData.token === "string" &&
    tokenData.token.length > 0 ?
    [tokenData.token] :
    [];

  const isDriver = userData &&
    String(userData.role || "").toLowerCase() === "driver";
  const requestIds = isDriver ? getOrderRequestIds(userData) : [];
  const pendingCount = requestIds.length;

  await sendToTokens(tokens, {
    role: "driver",
    action: pendingCount > 0 ? "start_alarm" : "stop_alarm",
    pendingCount: String(pendingCount),
    driverID: String(driverUID),
  });

  console.log(
      "Biljos rider request state:",
      driverUID,
      "pending requests:",
      pendingCount,
  );
}

/**
 * Restaurant trigger. Trigger path and status calculation are unchanged.
 */
exports.biljosOrderAlert = onDocumentWritten(
    {
      document: "restaurant_orders/{orderId}",
      region: "asia-south1",
    },
    async (event) => {
      try {
        const beforeExists = event.data.before.exists;
        const afterExists = event.data.after.exists;
        const beforeData = beforeExists ? event.data.before.data() : null;
        const afterData = afterExists ? event.data.after.data() : null;

        const vendorIDs = new Set();
        if (beforeData && beforeData.vendorID) {
          vendorIDs.add(String(beforeData.vendorID));
        }
        if (afterData && afterData.vendorID) {
          vendorIDs.add(String(afterData.vendorID));
        }

        for (const vendorID of vendorIDs) {
          await sendRestaurantAlert(vendorID);
        }
      } catch (error) {
        console.error("Biljos Order Alert Function Error:", error);
      }
    },
);

/**
 * Rider trigger. Trigger path and orderRequestData logic are unchanged.
 */
exports.biljosRiderRequestAlert = onDocumentWritten(
    {
      document: "users/{driverUID}",
      region: "asia-south1",
    },
    async (event) => {
      try {
        const beforeExists = event.data.before.exists;
        const afterExists = event.data.after.exists;
        const beforeData = beforeExists ? event.data.before.data() : null;
        const afterData = afterExists ? event.data.after.data() : null;
        const driverUID = event.params.driverUID;

        const beforeIsDriver = beforeData &&
          String(beforeData.role || "").toLowerCase() === "driver";
        const afterIsDriver = afterData &&
          String(afterData.role || "").toLowerCase() === "driver";

        const beforeIDs = beforeIsDriver ? getOrderRequestIds(beforeData) : [];
        const afterIDs = afterIsDriver ? getOrderRequestIds(afterData) : [];

        if (
          beforeExists &&
          afterExists &&
          beforeIsDriver === afterIsDriver &&
          JSON.stringify(beforeIDs) === JSON.stringify(afterIDs)
        ) {
          return;
        }

        await sendRiderRequestAlert(
            driverUID,
            afterExists && afterIsDriver ? afterData : null,
        );
      } catch (error) {
        console.error("Biljos Rider Request Alert Function Error:", error);
      }
    },
);
