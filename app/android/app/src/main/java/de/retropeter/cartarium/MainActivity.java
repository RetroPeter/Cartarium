package de.retropeter.cartarium;

import android.Manifest;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.os.PowerManager;
import android.provider.Settings;

import androidx.annotation.NonNull;

import com.ryanheise.audioservice.AudioServiceActivity;

import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

/**
 * Freigaben fuer die Hoerbuch-Wiedergabe im Hintergrund: Ab Android 13 zeigt das
 * System die Steuerung (Benachrichtigung, Sperrbildschirm) nur mit
 * Benachrichtigungs-Erlaubnis, und ohne Akku-Ausnahme beenden manche Hersteller
 * wie ColorOS die Wiedergabe nach einer Weile.
 */
public class MainActivity extends AudioServiceActivity {
    private static final String CHANNEL = "cartarium/system";

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL).setMethodCallHandler((call, result) -> {
            switch (call.method) {
                case "notifications":
                    requestNotifications();
                    break;
                case "battery":
                    requestBatteryExemption();
                    break;
                default:
                    result.notImplemented();
                    return;
            }
            result.success(null);
        });
    }

    private void requestNotifications() {
        // Nach zweimaliger Ablehnung blendet Android den Dialog selbst nicht mehr ein
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[] {Manifest.permission.POST_NOTIFICATIONS}, 1);
        }
    }

    private void requestBatteryExemption() {
        PowerManager power = getSystemService(PowerManager.class);
        if (power.isIgnoringBatteryOptimizations(getPackageName())) return;
        startActivity(new Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:" + getPackageName())));
    }
}
