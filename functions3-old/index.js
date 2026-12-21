// Functions are 2nd gen so the dispatch trigger can listen on a named Firestore database.
// Which database is used comes from FIRESTORE_DB in functions/.env (staging or (default)).
var { onCall } = require('firebase-functions/v2/https');
var admin = require('firebase-admin');

// No key file: the deployed function signs in as its own service account.
admin.initializeApp();

var delivery = require('./products/delivery');

//Multivendor delivery function
exports.deliveryDispatch = delivery.dispatch

//Delete auth user function
exports.deleteUser = onCall(async (request) => {
    var data = request.data || {};
    if (!data.uid) {
        return { result: 'Error deleting user', success: false, message: 'uid is required' };
    }
    try {
        await admin.auth().deleteUser(data.uid);
        console.log('Successfully deleted user', data.uid);
        return { result: 'Successfully deleted user', success: true };
    } catch (error) {
        // send the real error back so the caller can show it
        console.log('Error deleting user:', data.uid, error);
        return {
            result: 'Error deleting user',
            success: false,
            code: error.code || '',
            message: error.message || String(error)
        };
    }
});
