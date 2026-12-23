package com.moat.depth;

import android.content.res.AssetManager;
import android.util.Log;

import com.taobao.android.mnn.MNNNetNative;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public class ZipDepthPlugin extends GodotPlugin {
    private static final String TAG = "ZipDepthPlugin";
    private static final int W = 320;
    private static final int H = 192;
    private static final int N = W * H;

    private final ExecutorService executor = Executors.newSingleThreadExecutor();
    private long net = 0L;
    private long session = 0L;
    private long inputTensor = 0L;
    private long outputTensor = 0L;
    private boolean initAttempted = false;
    private boolean ready = false;

    private final float[] rgb = new float[3 * N];
    private final float[] depth = new float[N];
    private final float[] smooth = new float[N];
    private final float[] temp = new float[N];
    private final float[] ordered = new float[N / 8];

    public ZipDepthPlugin(Godot godot) {
        super(godot);
    }

    @Override
    public String getPluginName() {
        return "ZipDepthPlugin";
    }

    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> signals = new HashSet<>();
        signals.add(new SignalInfo("depth_ready", String.class, byte[].class));
        return signals;
    }

    private byte[] readAssetBytes(AssetManager assets, String path) throws Exception {
        try (InputStream is = assets.open(path);
             ByteArrayOutputStream bos = new ByteArrayOutputStream()) {
            byte[] buf = new byte[16384];
            int n;
            while ((n = is.read(buf)) != -1) {
                bos.write(buf, 0, n);
            }
            return bos.toByteArray();
        }
    }

    private void ensureModel() {
        if (initAttempted) return;
        initAttempted = true;
        try {
            long t0 = System.currentTimeMillis();
            AssetManager assets = getActivity().getAssets();
            byte[] modelBytes = readAssetBytes(assets, "stereo/depth_cpu.mnn");
            net = MNNNetNative.nativeCreateNetFromBuffer(modelBytes);
            if (net == 0L) throw new RuntimeException("nativeCreateNetFromBuffer returned 0");
            session = MNNNetNative.nativeCreateSession(net, 0, 1, null, null);
            if (session == 0L) throw new RuntimeException("nativeCreateSession returned 0");
            inputTensor = MNNNetNative.nativeGetSessionInput(net, session, "src");
            outputTensor = MNNNetNative.nativeGetSessionOutput(net, session, "depth");
            if (inputTensor == 0L || outputTensor == 0L) {
                throw new RuntimeException("missing src/depth tensor");
            }
            ready = true;
            Log.i(TAG, "ZipDepth MNN model ready in " + (System.currentTimeMillis() - t0) + "ms");
        } catch (Throwable e) {
            Log.e(TAG, "Failed to init ZipDepth MNN model", e);
            ready = false;
        }
    }

    private void soften(float[] inArr, float[] outArr, int length, int stride, int lines, int step) {
        final int radius = 3;
        final float denom = (float) (2 * radius + 1);
        for (int line = 0; line < lines; line++) {
            int base = line * step;
            float sum = 0f;
            for (int i = -radius; i <= radius; i++) {
                sum += inArr[base + Math.max(0, i) * stride];
            }
            for (int i = 0; i < length; i++) {
                outArr[base + i * stride] = sum / denom;
                sum += inArr[base + Math.min(length - 1, i + radius + 1) * stride]
                     - inArr[base + Math.max(0, i - radius) * stride];
            }
        }
    }

    @UsedByGodot
    public void estimateDepthAsync(final String id, final byte[] rgbBytes) {
        if (rgbBytes == null || rgbBytes.length < N * 3) {
            Log.w(TAG, "Invalid rgbBytes for " + id + " len=" + (rgbBytes == null ? -1 : rgbBytes.length));
            return;
        }
        executor.execute(() -> {
            ensureModel();
            if (!ready) return;
            try {
                long t0 = System.currentTimeMillis();
                // Planar top-first RGB [0..1]
                for (int i = 0; i < N; i++) {
                    int p = i * 3;
                    rgb[i]         = (rgbBytes[p]     & 255) / 255f;
                    rgb[N + i]     = (rgbBytes[p + 1] & 255) / 255f;
                    rgb[2 * N + i] = (rgbBytes[p + 2] & 255) / 255f;
                }
                MNNNetNative.nativeSetInputFloatData(net, inputTensor, rgb);
                int rc = MNNNetNative.nativeRunSession(net, session);
                if (rc != 0) {
                    Log.e(TAG, "nativeRunSession rc=" + rc);
                    return;
                }
                MNNNetNative.nativeTensorGetData(outputTensor, depth);

                // Robust 2% - 98% normalization
                for (int i = 0; i < ordered.length; i++) {
                    ordered[i] = depth[i * 8];
                }
                Arrays.sort(ordered);
                int k = ordered.length / 50;
                float low = ordered[k];
                float high = ordered[ordered.length - 1 - k];
                float span = Math.max(high - low, 0.003f);
                if (!Float.isFinite(low) || !Float.isFinite(span)) return;

                // Two-pass separable box smoothing (smooth depth transitions, sharp painting!)
                soften(depth, temp, W, 1, H, W);
                soften(temp, smooth, H, W, W, 1);

                byte[] out = new byte[N];
                for (int i = 0; i < N; i++) {
                    float v = (smooth[i] - low) / span;
                    if (v < 0f) v = 0f;
                    else if (v > 1f) v = 1f;
                    out[i] = (byte) Math.round(v * 255f);
                }
                Log.i(TAG, "Depth inferred for " + id + " in " + (System.currentTimeMillis() - t0) + "ms");
                emitSignal("depth_ready", id, out);
                try { Thread.sleep(25); } catch (InterruptedException ignored) {}
            } catch (Throwable e) {
                Log.e(TAG, "Depth inference error for " + id, e);
            }
        });
    }

    @Override
    public void onMainDestroy() {
        executor.execute(() -> {
            if (net != 0L) {
                try {
                    MNNNetNative.nativeReleaseNet(net);
                } catch (Throwable ignored) {}
                net = 0L;
                session = 0L;
            }
        });
        executor.shutdown();
    }
}
