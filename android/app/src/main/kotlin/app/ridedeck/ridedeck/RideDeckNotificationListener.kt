package app.ridedeck.ridedeck

import android.service.notification.NotificationListenerService

/**
 * Empty on purpose. Android only lets an app read other apps' media sessions
 * if it holds notification-listener access, so the app declares this service.
 * Notifications themselves are never read or stored.
 */
class RideDeckNotificationListener : NotificationListenerService()
