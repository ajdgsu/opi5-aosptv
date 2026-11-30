package com.opi5.keys;

import android.content.ActivityNotFoundException;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.view.KeyEvent;

/**
 * Turns the remote's TV and VOD keys into app launches.
 *
 * <p>Both keys are listed as global keys in the framework overlay, so they are
 * delivered here as a targeted {@code GLOBAL_BUTTON} broadcast instead of going
 * to the focused app.  SETUP needs no handling here: it is mapped straight to
 * KEYCODE_SETTINGS, which the system already routes to Settings.
 *
 * <p>No package is hardcoded.  Both intents are left for the system to resolve,
 * so the button follows the default app the user picked in Settings, and a
 * choice between several apps is offered by the system chooser.
 */
public class GlobalKeyReceiver extends BroadcastReceiver {

    @Override
    public void onReceive(Context context, Intent intent) {
        KeyEvent event = intent.getParcelableExtra(Intent.EXTRA_KEY_EVENT, KeyEvent.class);
        if (event == null || event.getAction() != KeyEvent.ACTION_DOWN) {
            return;
        }

        switch (event.getKeyCode()) {
            case KeyEvent.KEYCODE_TV:
                start(context, tvIntent(), homeIntent());
                break;
            case KeyEvent.KEYCODE_PROG_BLUE:
                start(context, playerIntent(), homeIntent());
                break;
            default:
                break;
        }
    }

    /** The TV app: a leanback app, resolved by the system. */
    private static Intent tvIntent() {
        return new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LEANBACK_LAUNCHER);
    }

    /** Whatever handles video playback by default. */
    private static Intent playerIntent() {
        return new Intent(Intent.ACTION_VIEW).setType("video/*");
    }

    private static Intent homeIntent() {
        return new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME);
    }

    /**
     * Starts the first intent the system can resolve.  Resolution is left to
     * ActivityManager rather than done with PackageManager here: the app is
     * subject to package visibility, ActivityManager is not.
     */
    private static void start(Context context, Intent... candidates) {
        for (Intent candidate : candidates) {
            if (candidate == null) {
                continue;
            }
            try {
                context.startActivity(candidate.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK
                        | Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED));
                return;
            } catch (ActivityNotFoundException e) {
                // Try the next candidate.
            }
        }
    }
}
