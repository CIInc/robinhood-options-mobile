var admin = require("firebase-admin");
const fs = require('fs');
const path = require('path');

const serviceAccountPath = process.env.GOOGLE_APPLICATION_CREDENTIALS;
if (!serviceAccountPath) {
    throw new Error(
        'Set GOOGLE_APPLICATION_CREDENTIALS to the service-account JSON file path.'
    );
}

const resolvedServiceAccountPath = path.resolve(serviceAccountPath);
if (!fs.existsSync(resolvedServiceAccountPath)) {
    throw new Error(
        `Service-account file not found: ${resolvedServiceAccountPath}`
    );
}

const serviceAccount = require(resolvedServiceAccountPath);

// Initialize Firebase Admin SDK
admin.initializeApp({
    credential: admin.credential.cert(serviceAccount)
});

// Existing admin user IDs
const adminUserIds = [
    'B9Md1AXbK3OFoZxTZqhhpY7a3ik1', // Aymeric's phone
    'LUNvWnggPjYHtfzekOOQyJyLZNl2', // Tom's phone
];

async function grantAdminRole(uid) {
    await admin.auth().setCustomUserClaims(uid, {
        role: 'admin'
    });
    const user = await admin.auth().getUser(uid);
    console.log(`${user.uid} ${user.displayName} <${user.email}>`);
}

async function main() {
    console.log('Assigning admin role to configured user IDs:');
    for (const uid of adminUserIds) {
        await grantAdminRole(uid);
    }

    if (process.env.ADMIN_EMAIL !== undefined) {
        const email = process.env.ADMIN_EMAIL.trim();
        if (!email) {
            throw new Error('ADMIN_EMAIL must contain a login email address.');
        }

        const user = await admin.auth().getUserByEmail(email);
        console.log(`Assigning admin role to ${email}:`);
        await grantAdminRole(user.uid);
    }
}

main().catch(error => {
    console.error('Failed to assign admin role:', error);
    process.exitCode = 1;
});

// // Migrate events
// try {
//     const collectionRef = admin.firestore().collection('events');

//     collectionRef.get()
//         .then(snapshot => {
//             snapshot.forEach(doc => {
//                 const data = doc.data();
//                 if (data.isPrivate == null) {
//                     console.log(`Document ID: ${doc.id}`);
//                     data.isPrivate = false;
//                     collectionRef.doc(doc.id).update(data);
//                 }
//             });
//         })
//         .catch(err => {
//             console.error('Error getting documents', err);
//         });
// } catch (error) {
//     console.error('Error updating document:', error);
// }

// // Migrate groups
// try {
//     const collectionRef = admin.firestore().collection('groups');

//     collectionRef.get()
//         .then(snapshot => {
//             snapshot.forEach(doc => {
//                 const data = doc.data();
//                 if (data.isPrivate == null) {
//                     console.log(`Document ID: ${doc.id}`);
//                     data.isPrivate = false;
//                     collectionRef.doc(doc.id).update(data);
//                 }
//             });
//         })
//         .catch(err => {
//             console.error('Error getting documents', err);
//         });
// } catch (error) {
//     console.error('Error updating document:', error);
// }

// // Migrate golfers
// try {
//     const collectionRef = admin.firestore().collectionGroup('golfers');

//     collectionRef.get()
//         .then(snapshot => {
//             snapshot.forEach(doc => {
//                 const data = doc.data();
//                 if (data.isPrivate == null) {
//                     console.log(`Document ID: ${doc.id}`);
//                     data.isPrivate = false;
//                     doc.ref.update(data);
//                 }
//             });
//         })
//         .catch(err => {
//             console.error('Error getting documents', err);
//         });
// } catch (error) {
//     console.error('Error updating document:', error);
// }
