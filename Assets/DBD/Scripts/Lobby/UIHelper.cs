using UnityEngine;

public static class UIHelper
{
    public static Texture2D Gradient(int w, int h, Color top, Color bottom)
    {
        var t = new Texture2D(w, h);
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
                t.SetPixel(x, y, Color.Lerp(top, bottom, y / (float)h));
        t.Apply(); return t;
    }

    public static Texture2D Bordered(int w, int h, Color fill, Color border, int b = 1)
    {
        var t = new Texture2D(w, h);
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
                t.SetPixel(x, y, (x < b || y < b || x >= w - b || y >= h - b) ? border : fill);
        t.Apply(); return t;
    }

    public static Texture2D Rounded(int w, int h, Color fill, float r)
    {
        var t = new Texture2D(w, h);
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
            {
                bool corner = (x < r && y < r && Vector2.Distance(new Vector2(x, y), Vector2.zero) > r) ||
                              (x > w - r - 1 && y < r && Vector2.Distance(new Vector2(x, y), new Vector2(w - 1, 0)) > r) ||
                              (x < r && y > h - r - 1 && Vector2.Distance(new Vector2(x, y), new Vector2(0, h - 1)) > r) ||
                              (x > w - r - 1 && y > h - r - 1 && Vector2.Distance(new Vector2(x, y), new Vector2(w - 1, h - 1)) > r);
                t.SetPixel(x, y, corner ? Color.clear : fill);
            }
        t.Apply(); return t;
    }

    public static Texture2D Felt(int w, int h, Color baseColor)
    {
        var t = new Texture2D(w, h);
        System.Random rng = new System.Random(42);
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
            {
                float noise = (float)(rng.NextDouble() - 0.5) * 0.04f;
                Color c = baseColor + new Color(noise, noise, noise, 0);
                c.a = baseColor.a;
                t.SetPixel(x, y, c);
            }
        t.Apply(); return t;
    }

    public static Texture2D Wood(int w, int h, Color dark, Color light)
    {
        var t = new Texture2D(w, h);
        System.Random rng = new System.Random(123);
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
            {
                float grain = Mathf.Sin(y * 0.3f + x * 0.01f) * 0.5f + 0.5f;
                float noise = (float)(rng.NextDouble() - 0.5) * 0.06f;
                Color c = Color.Lerp(dark, light, grain + noise);
                c.a = Mathf.Lerp(dark.a, light.a, grain + noise);
                t.SetPixel(x, y, c);
            }
        t.Apply(); return t;
    }

    public static Texture2D CardBack(int w, int h)
    {
        var t = new Texture2D(w, h);
        Color bg = new Color(0.22f, 0.04f, 0.04f, 0.85f);
        Color accent = new Color(0.40f, 0.08f, 0.08f, 0.90f);
        for (int y = 0; y < h; y++)
            for (int x = 0; x < w; x++)
            {
                bool diamond = (Mathf.Abs(x - w / 2) + Mathf.Abs(y - h / 2)) < Mathf.Min(w, h) / 4;
                t.SetPixel(x, y, diamond ? accent : bg);
            }
        t.SetPixel(w / 2, h / 2, new Color(0.75f, 0.62f, 0.25f, 0.9f));
        t.Apply(); return t;
    }

    public static Texture2D Flat(Color c, int w = 4, int h = 4)
    {
        var t = new Texture2D(w, h);
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) t.SetPixel(x, y, c);
        t.Apply(); return t;
    }

    public static GUIStyle Style(Texture2D n, Texture2D h, Texture2D a, float bright, int fs,
        FontStyle fw, TextAnchor ta, RectOffset p, int fw2, int fh, bool stretch)
    {
        return new GUIStyle
        {
            normal = { background = n, textColor = new Color(bright, bright, bright) },
            hover = { background = h, textColor = new Color(1, 1, 1) },
            active = { background = a, textColor = new Color(1, 1, 1) },
            fontSize = fs, fontStyle = fw, alignment = ta, padding = p,
            fixedWidth = fw2 < 0 ? 0 : fw2, fixedHeight = fh < 0 ? 0 : fh,
            stretchWidth = stretch
        };
    }

    public static void DrawBorder(Rect r, Color c, int thickness)
    {
        GUI.DrawTexture(new Rect(r.x, r.y, r.width, thickness), Flat(c));
        GUI.DrawTexture(new Rect(r.x, r.y + r.height - thickness, r.width, thickness), Flat(c));
        GUI.DrawTexture(new Rect(r.x, r.y, thickness, r.height), Flat(c));
        GUI.DrawTexture(new Rect(r.x + r.width - thickness, r.y, thickness, r.height), Flat(c));
    }

    public static void DrawShadow(Rect r, float offset = 3, Color? shadowColor = null)
    {
        Color sc = shadowColor ?? new Color(0, 0, 0, 0.3f);
        GUI.DrawTexture(new Rect(r.x + offset, r.y + offset, r.width, r.height), Flat(sc));
    }
}
