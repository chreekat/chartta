package net.chreekat.chartta.haskell;

import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import java.io.IOException;
import java.io.RandomAccessFile;

/** Pictures that are a part of a file: see Phone/Elevation.hs. */
public final class Picture {
    private Picture() {}

    /** Null if those bytes are no picture. */
    public static Bitmap within(String path, long offset, int size) throws IOException {
        byte[] bytes = new byte[size];
        try (RandomAccessFile file = new RandomAccessFile(path, "r")) {
            file.seek(offset);
            file.readFully(bytes);
        }
        BitmapFactory.Options exact = new BitmapFactory.Options();
        exact.inScaled = false;
        exact.inPremultiplied = false;
        return BitmapFactory.decodeByteArray(bytes, 0, size, exact);
    }
}
