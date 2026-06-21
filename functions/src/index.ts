import {createHash} from 'node:crypto';
import {initializeApp} from 'firebase-admin/app';
import {FieldValue, Timestamp, getFirestore} from 'firebase-admin/firestore';
import {HttpsError, onCall} from 'firebase-functions/v2/https';
import {onMessagePublished} from 'firebase-functions/v2/pubsub';
import {logger} from 'firebase-functions';
import {google} from 'googleapis';

initializeApp();

const db = getFirestore();
const PACKAGE_NAME = 'com.KnkLtd.InvoiceIQ';
const MONTHLY = 'premium_monthly';
const YEARLY = 'premium_yearly';
const LIFETIME = 'premium_lifetime';
const PRODUCTS = new Set([MONTHLY, YEARLY, LIFETIME]);
const TRIAL_DAYS = 7;
const REGION = 'us-central1';

async function ensurePremiumCatalog() {
  const ref = db.collection('appConfig').doc('premiumPlans');
  const snapshot = await ref.get();
  if (snapshot.exists) return;
  await ref.set({
    plans: {
      [MONTHLY]: {
        title: 'Monthly',
        subtitle: 'Flexible monthly access',
        enabled: true,
        displayOrder: 1,
        indiaReferencePrice: '₹49',
      },
      [YEARLY]: {
        title: 'Yearly',
        subtitle: 'Best subscription value',
        enabled: true,
        displayOrder: 2,
        indiaReferencePrice: '₹499',
      },
      [LIFETIME]: {
        title: 'Lifetime',
        subtitle: 'Pay once, keep premium forever',
        enabled: true,
        displayOrder: 3,
        indiaReferencePrice: '₹4999',
      },
    },
    benefits: [
      'No Ads',
      'Unlimited Usage',
      'Multiple Files & Folder Import',
      'Batch AI Invoice Processing',
      'PDF Export',
      'Backup & Sync',
    ],
    pricingSource: 'GOOGLE_PLAY',
    note: 'Regional checkout prices are configured in Google Play Console. Firebase values are display references only.',
    updatedAt: FieldValue.serverTimestamp(),
  });
}
type Entitlement = {
  isPremium: boolean;
  premiumType: 'free' | 'trial' | 'monthly' | 'yearly' | 'lifetime';
  lifetimePurchased: boolean;
  trialStartDate: Date | null;
  trialEndDate: Date | null;
  subscriptionExpiryDate: Date | null;
};

function asDate(value: unknown): Date | null {
  if (value instanceof Timestamp) return value.toDate();
  if (value instanceof Date) return value;
  if (typeof value === 'string' || typeof value === 'number') {
    const date = new Date(value);
    return Number.isNaN(date.getTime()) ? null : date;
  }
  return null;
}

function tokenHash(token: string): string {
  return createHash('sha256').update(token).digest('hex');
}

function publicEntitlement(value: Entitlement) {
  return {
    isPremium: value.isPremium,
    premiumType: value.premiumType,
    lifetimePurchased: value.lifetimePurchased,
    trialStartDate: value.trialStartDate?.toISOString() ?? null,
    trialEndDate: value.trialEndDate?.toISOString() ?? null,
    subscriptionExpiryDate: value.subscriptionExpiryDate?.toISOString() ?? null,
  };
}

function entitlementFromData(data: FirebaseFirestore.DocumentData | undefined): Entitlement {
  const now = new Date();
  const trialStartDate = asDate(data?.trialStartDate);
  const trialEndDate = asDate(data?.trialEndDate);
  const subscriptionExpiryDate = asDate(data?.subscriptionExpiryDate);
  const lifetimePurchased = data?.lifetimePurchased === true;
  const subscriptionActive = subscriptionExpiryDate != null && subscriptionExpiryDate > now;
  const trialActive = trialEndDate != null && trialEndDate > now;
  const premiumType = lifetimePurchased
    ? 'lifetime'
    : subscriptionActive
      ? data?.premiumType === 'yearly' ? 'yearly' : 'monthly'
      : trialActive ? 'trial' : 'free';
  return {
    isPremium: lifetimePurchased || subscriptionActive || trialActive,
    premiumType,
    lifetimePurchased,
    trialStartDate,
    trialEndDate,
    subscriptionExpiryDate,
  };
}

async function getOrCreateEntitlement(uid: string): Promise<Entitlement> {
  const userRef = db.collection('users').doc(uid);
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(userRef);
    const data = snapshot.data();
    if (!data?.trialStartDate || !data?.trialEndDate) {
      const start = new Date();
      const end = new Date(start.getTime() + TRIAL_DAYS * 24 * 60 * 60 * 1000);
      transaction.set(userRef, {
        isPremium: true,
        premiumType: 'trial',
        trialStartDate: Timestamp.fromDate(start),
        trialEndDate: Timestamp.fromDate(end),
        lifetimePurchased: data?.lifetimePurchased === true,
        createdAt: data?.createdAt ?? FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      }, {merge: true});
      return entitlementFromData({...data, trialStartDate: start, trialEndDate: end});
    }
    const entitlement = entitlementFromData(data);
    transaction.set(userRef, {
      isPremium: entitlement.isPremium,
      premiumType: entitlement.premiumType,
      updatedAt: FieldValue.serverTimestamp(),
    }, {merge: true});
    return entitlement;
  });
}

async function publisherApi() {
  const auth = new google.auth.GoogleAuth({
    scopes: ['https://www.googleapis.com/auth/androidpublisher'],
  });
  return google.androidpublisher({version: 'v3', auth});
}

async function verifySubscription(productId: string, purchaseToken: string) {
  const publisher = await publisherApi();
  const response = await publisher.purchases.subscriptionsv2.get({
    packageName: PACKAGE_NAME,
    token: purchaseToken,
  });
  const purchase = response.data;
  const matchingLine = purchase.lineItems?.find((line) => line.productId === productId);
  if (!matchingLine) throw new HttpsError('failed-precondition', 'Purchase product does not match.');
  const expiry = asDate(matchingLine.expiryTime);
  const inactiveStates = new Set([
    'SUBSCRIPTION_STATE_EXPIRED',
    'SUBSCRIPTION_STATE_REVOKED',
    'SUBSCRIPTION_STATE_PENDING',
    'SUBSCRIPTION_STATE_UNSPECIFIED',
  ]);
  const active = expiry != null && expiry > new Date() && !inactiveStates.has(purchase.subscriptionState ?? '');
  return {active, expiry, orderId: purchase.latestOrderId ?? null, state: purchase.subscriptionState ?? null};
}

async function verifyLifetime(purchaseToken: string) {
  const publisher = await publisherApi();
  const response = await publisher.purchases.products.get({
    packageName: PACKAGE_NAME,
    productId: LIFETIME,
    token: purchaseToken,
  });
  return {
    active: response.data.purchaseState === 0,
    orderId: response.data.orderId ?? null,
    purchaseTime: asDate(response.data.purchaseTimeMillis ?? null),
  };
}

async function claimToken(uid: string, productId: string, purchaseToken: string, metadata: object) {
  const ref = db.collection('playPurchaseTokens').doc(tokenHash(purchaseToken));
  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const existingUid = snapshot.data()?.uid;
    if (existingUid && existingUid !== uid) {
      throw new HttpsError('permission-denied', 'This purchase belongs to another account.');
    }
    transaction.set(ref, {
      uid,
      productId,
      packageName: PACKAGE_NAME,
      purchaseToken,
      ...metadata,
      updatedAt: FieldValue.serverTimestamp(),
      createdAt: snapshot.data()?.createdAt ?? FieldValue.serverTimestamp(),
    }, {merge: true});
  });
}

async function verifyAndStore(uid: string, productId: string, purchaseToken: string): Promise<Entitlement> {
  if (productId === LIFETIME) {
    const verified = await verifyLifetime(purchaseToken);
    if (!verified.active) throw new HttpsError('failed-precondition', 'Lifetime purchase is not active.');
    await claimToken(uid, productId, purchaseToken, verified);
    await db.collection('users').doc(uid).set({
      isPremium: true,
      premiumType: 'lifetime',
      lifetimePurchased: true,
      purchaseProductId: productId,
      purchaseOrderId: verified.orderId,
      purchaseVerifiedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    }, {merge: true});
  } else {
    const verified = await verifySubscription(productId, purchaseToken);
    if (!verified.active || !verified.expiry) {
      throw new HttpsError('failed-precondition', 'Subscription is not active.');
    }
    await claimToken(uid, productId, purchaseToken, verified);
    await db.collection('users').doc(uid).set({
      isPremium: true,
      premiumType: productId === YEARLY ? 'yearly' : 'monthly',
      lifetimePurchased: false,
      subscriptionExpiryDate: Timestamp.fromDate(verified.expiry),
      subscriptionState: verified.state,
      purchaseProductId: productId,
      purchaseOrderId: verified.orderId,
      purchaseVerifiedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    }, {merge: true});
  }
  const snapshot = await db.collection('users').doc(uid).get();
  return entitlementFromData(snapshot.data());
}

export const getPremiumEntitlement = onCall({region: REGION}, async (request) => {
  await ensurePremiumCatalog();
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in is required.');
  return publicEntitlement(await getOrCreateEntitlement(request.auth.uid));
});

export const verifyPlayPurchase = onCall({region: REGION, timeoutSeconds: 60}, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in is required.');
  const productId = String(request.data?.productId ?? '');
  const purchaseToken = String(request.data?.purchaseToken ?? '').trim();
  if (!PRODUCTS.has(productId) || purchaseToken.length < 20) {
    throw new HttpsError('invalid-argument', 'Invalid Play purchase data.');
  }
  return publicEntitlement(await verifyAndStore(request.auth.uid, productId, purchaseToken));
});

export const playBillingNotifications = onMessagePublished(
  {topic: 'play-billing-notifications', region: REGION, timeoutSeconds: 60},
  async (event) => {
    const encoded = event.data.message.data;
    if (!encoded) return;
    const notification = JSON.parse(Buffer.from(encoded, 'base64').toString('utf8'));
    const purchaseToken = notification.subscriptionNotification?.purchaseToken
      ?? notification.oneTimeProductNotification?.purchaseToken;
    if (!purchaseToken) return;
    const tokenDoc = await db.collection('playPurchaseTokens').doc(tokenHash(purchaseToken)).get();
    const tokenData = tokenDoc.data();
    if (!tokenData?.uid || !tokenData?.productId) {
      logger.warn('RTDN received for an unclaimed purchase token.');
      return;
    }
    try {
      await verifyAndStore(tokenData.uid, tokenData.productId, purchaseToken);
    } catch (error) {
      logger.warn('Purchase became inactive; refreshing entitlement.', error);
      const userRef = db.collection('users').doc(tokenData.uid);
      const user = await userRef.get();
      if (tokenData.productId !== LIFETIME) {
        const data = user.data();
        const trialEnd = asDate(data?.trialEndDate);
        const trialActive = trialEnd != null && trialEnd > new Date();
        await userRef.set({
          isPremium: data?.lifetimePurchased === true || trialActive,
          premiumType: data?.lifetimePurchased === true ? 'lifetime' : trialActive ? 'trial' : 'free',
          subscriptionExpiryDate: null,
          subscriptionState: 'INACTIVE',
          updatedAt: FieldValue.serverTimestamp(),
        }, {merge: true});
      }
    }
  },
);