using Unity.Netcode;
using UnityEngine;

public class LobbyUI : MonoBehaviour
{
    private Texture2D _panelBg, _btnN, _btnH, _btnA,
                      _subN, _subH, _subA, _subS,
                      _ready, _readyH, _readyA, _cancel,
                      _goldLine, _glow;
    private GUIStyle _playStyle, _subStyle, _subSelStyle, _bottomStyle, _statusStyle,
                     _qHead, _qRole, _qPlayer, _qLeave,
                     _readyStyle, _cancelStyle, _titleStyle;
    private int _selIdx = -1;
    private bool _navOpen = true, _inQueue;
    private int _myRole;
    private bool _localReady;
    private float _lastS;

    void Awake()
    {
        var dark = new Color(0.08f, 0.05f, 0.03f, 0.55f);
        var felt = new Color(0.04f, 0.10f, 0.04f, 0.50f);
        var card = new Color(0.22f, 0.04f, 0.04f, 0.60f);
        var cardH = new Color(0.32f, 0.08f, 0.08f, 0.70f);
        var cardA = new Color(0.38f, 0.10f, 0.10f, 0.80f);
        var btn = new Color(0.10f, 0.08f, 0.06f, 0.50f);
        var btnH = new Color(0.18f, 0.14f, 0.10f, 0.60f);
        var btnA = new Color(0.25f, 0.20f, 0.14f, 0.70f);
        var gold = new Color(0.75f, 0.62f, 0.25f, 0.70f);

        _panelBg = UIHelper.Felt(16, 16, new Color(0.04f, 0.08f, 0.04f, 0.45f));
        _btnN = UIHelper.Bordered(8, 8, card, new Color(0.35f, 0.06f, 0.06f, 0.8f), 1);
        _btnH = UIHelper.Bordered(8, 8, cardH, new Color(0.45f, 0.10f, 0.10f, 0.85f), 1);
        _btnA = UIHelper.Bordered(8, 8, cardA, new Color(0.30f, 0.04f, 0.04f, 0.85f), 1);
        _subN = UIHelper.Bordered(8, 8, btn, new Color(0.15f, 0.12f, 0.08f, 0.6f), 1);
        _subH = UIHelper.Bordered(8, 8, btnH, new Color(0.22f, 0.18f, 0.12f, 0.65f), 1);
        _subA = UIHelper.Bordered(8, 8, btnA, new Color(0.18f, 0.14f, 0.08f, 0.7f), 1);
        _subS = UIHelper.Bordered(8, 8, gold, new Color(0.85f, 0.72f, 0.30f, 0.85f), 1);
        _ready = UIHelper.Bordered(8, 8, new Color(0.04f, 0.25f, 0.04f, 0.80f), new Color(0.06f, 0.35f, 0.06f, 0.85f), 2);
        _readyH = UIHelper.Bordered(8, 8, new Color(0.08f, 0.35f, 0.08f, 0.85f), new Color(0.10f, 0.45f, 0.10f, 0.90f), 2);
        _readyA = UIHelper.Bordered(8, 8, new Color(0.03f, 0.18f, 0.03f, 0.90f), new Color(0.04f, 0.25f, 0.04f, 0.90f), 2);
        _cancel = UIHelper.Bordered(8, 8, new Color(0.35f, 0.08f, 0.08f, 0.80f), new Color(0.45f, 0.10f, 0.10f, 0.85f), 2);
        _goldLine = UIHelper.Flat(new Color(0.75f, 0.62f, 0.25f, 0.50f));
        _glow = UIHelper.Gradient(16, 16, new Color(0.75f, 0.62f, 0.25f, 0.15f), new Color(0.75f, 0.62f, 0.25f, 0));

        _titleStyle = new GUIStyle { normal = { textColor = new Color(0.85f, 0.72f, 0.30f) }, fontSize = 18, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleCenter, padding = new RectOffset(8, 8, 14, 4) };
        _playStyle = UIHelper.Style(_btnN, _btnH, _btnA, 0.95f, 15, FontStyle.Bold, TextAnchor.MiddleLeft, new RectOffset(16, 12, 10, 10), -1, 40, true);
        _subStyle = UIHelper.Style(_subN, _subH, _subA, 0.82f, 14, FontStyle.Normal, TextAnchor.MiddleLeft, new RectOffset(30, 8, 8, 8), -1, 36, true);
        _subSelStyle = UIHelper.Style(_subS, _subS, _subS, 1f, 14, FontStyle.Bold, TextAnchor.MiddleLeft, new RectOffset(30, 8, 8, 8), -1, 36, true);
        _bottomStyle = UIHelper.Style(_btnN, _btnH, _btnA, 0.80f, 13, FontStyle.Bold, TextAnchor.MiddleCenter, new RectOffset(10, 10, 10, 10), -1, 38, true);
        _qLeave = UIHelper.Style(_subN, _subH, _subA, 0.75f, 12, FontStyle.Normal, TextAnchor.MiddleCenter, new RectOffset(8, 8, 6, 6), -1, 30, true);
        _readyStyle = UIHelper.Style(_ready, _readyH, _readyA, 0.95f, 16, FontStyle.Bold, TextAnchor.MiddleCenter, new RectOffset(20, 20, 14, 14), 160, 48, false);
        _cancelStyle = UIHelper.Style(_cancel, _readyH, _readyA, 0.95f, 16, FontStyle.Bold, TextAnchor.MiddleCenter, new RectOffset(20, 20, 14, 14), 160, 48, false);
        _statusStyle = new GUIStyle { normal = { textColor = new Color(0.70f, 0.70f, 0.70f) }, fontSize = 10, fontStyle = FontStyle.Bold, alignment = TextAnchor.UpperRight, richText = true };
        _qHead = new GUIStyle { normal = { textColor = new Color(0.92f, 0.92f, 0.92f) }, fontSize = 14, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft, padding = new RectOffset(16, 8, 10, 4) };
        _qRole = new GUIStyle { normal = { textColor = new Color(0.85f, 0.75f, 0.40f) }, fontSize = 13, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft, padding = new RectOffset(16, 8, 2, 6) };
        _qPlayer = new GUIStyle { normal = { textColor = new Color(0.80f, 0.80f, 0.80f) }, fontSize = 12, fontStyle = FontStyle.Bold, alignment = TextAnchor.MiddleLeft, padding = new RectOffset(16, 4, 4, 4) };
        ApplyScale(Screen.height / 1080f);
    }

    void OnDestroy()
    {
        foreach (var t in new[] { _panelBg, _btnN, _btnH, _btnA, _subN, _subH, _subA, _subS, _ready, _readyH, _readyA, _cancel, _goldLine, _glow })
            if (t != null) Object.Destroy(t);
    }

    void OnGUI()
    {
        if (UIActive.current != UIActive.Screen.MainMenu) return;
        float s = Screen.height / 1080f;
        if (Mathf.Abs(s - _lastS) > 0.001f) { _lastS = s; ApplyScale(s); }
        float pw = 260 * s;

        Rect nav = new Rect(0, 0, pw, Screen.height);
        GUI.DrawTexture(nav, _panelBg, ScaleMode.StretchToFill);
        UIHelper.DrawBorder(nav, new Color(0.75f, 0.62f, 0.25f, 0.30f), 1);
        GUI.DrawTexture(new Rect(0, 0, pw, 3 * s), _goldLine, ScaleMode.StretchToFill);

        GUILayout.BeginArea(new Rect(4 * s, 4 * s, pw - 8 * s, Screen.height - 8 * s));
        if (_inQueue) DrawQ(s); else DrawNav(s);
        GUILayout.EndArea();

        GUI.Label(new Rect(Screen.width - 185 * s, 8 * s, 175 * s, 20 * s), "PUBLIC  TEST BUILD", _statusStyle);

        if (_inQueue) DrawReady(s);
    }

    void DrawNav(float s)
    {
        GUILayout.Label("\u2660  V O I D B O U N D", _titleStyle);

        GUI.DrawTexture(new Rect(16 * s, 44 * s, 260 * s - 32 * s, 1), _goldLine);
        GUILayout.Space(6 * s);

        // If not connected, show host/join prompt
        if (NetworkManager.Singleton == null || !NetworkManager.Singleton.IsListening)
        {
            GUILayout.Space(6 * s);
            GUILayout.Label("NOT CONNECTED", _statusStyle);
            GUILayout.Space(4 * s);
            if (GUILayout.Button("HOST GAME", _bottomStyle))
                NetworkManager.Singleton.StartHost();
            GUILayout.Space(3 * s);
            if (GUILayout.Button("JOIN GAME", _bottomStyle))
                NetworkManager.Singleton.StartClient();
            GUILayout.FlexibleSpace();
            return;
        }

        string lbl = _navOpen ? "\u25BC  PLAY" : "\u25BA  PLAY";
        if (GUILayout.Button(lbl, _playStyle)) _navOpen = !_navOpen;

        if (_navOpen)
        {
            GUILayout.Space(2 * s);
            string[] labels = { "\u2660  KILLER", "\u2665  SURVIVOR", "\u2666  TUTORIAL" };
            int?[] roles = { 0, 1, null };
            for (int i = 0; i < labels.Length; i++)
            {
                bool sel = i == _selIdx;
                if (GUILayout.Button(labels[i], sel ? _subSelStyle : _subStyle))
                {
                    _selIdx = i;
                    if (roles[i].HasValue && LobbyManager.Instance != null)
                    {
                        _myRole = roles[i].Value; _inQueue = true; _localReady = false; _navOpen = false;
                        LobbyManager.Instance.SendSetRole(_myRole);
                    }
                    else if (i == 2)
                        UnityEngine.SceneManagement.SceneManager.LoadScene("Tutorial");
                }
            }
        }

        GUILayout.FlexibleSpace();

        GUILayout.Space(8 * s);

        if (GUILayout.Button("\u2660  KILLER LOADOUT", _bottomStyle)) { MoveCam(false); UIActive.loadoutIsKiller = true; UIActive.current = UIActive.Screen.Loadout; }
        GUILayout.Space(3 * s);
        if (GUILayout.Button("\u2665  SURVIVOR LOADOUT", _bottomStyle)) { MoveCam(false); UIActive.loadoutIsKiller = false; UIActive.current = UIActive.Screen.Loadout; }
        GUILayout.Space(3 * s);
        if (GUILayout.Button("\u2615  BAR", _bottomStyle)) { MoveCam(true); UIActive.current = UIActive.Screen.Store; }
        GUILayout.Space(16 * s);
    }

    void DrawQ(float s)
    {
        GUILayout.Space(16 * s);
        GUILayout.Label("\u25C9  IN QUEUE", _qHead);
        GUILayout.Label(_myRole == 0 ? "\u2660  KILLER" : "\u2665  SURVIVOR", _qRole);
        GUILayout.Space(10 * s);
        int cnt = LobbyManager.Instance != null ? LobbyManager.Instance.GetPlayerCount() : 0;
        GUILayout.Label($"Players: {cnt}", _qPlayer);
        GUILayout.FlexibleSpace();
        if (GUILayout.Button("LEAVE QUEUE", _qLeave))
        {
            _inQueue = false;
            _localReady = false;
            _selIdx = -1;
            if (LobbyManager.Instance != null && NetworkManager.Singleton != null)
            {
                var myId = NetworkManager.Singleton.LocalClientId;
                if (LobbyManager.Instance.IsReady(myId))
                    LobbyManager.Instance.SendToggleReady();
                LobbyManager.Instance.SendSetRole(2);
            }
        }
        GUILayout.Space(16 * s);
    }

    void DrawReady(float s)
    {
        float bw = 160 * s, bh = 48 * s;
        var r = new Rect(Screen.width - bw - 20 * s, Screen.height - bh - 20 * s, bw, bh);
        var st = _localReady ? _cancelStyle : _readyStyle;
        string lb = _localReady ? "CANCEL" : "READY";

        // glow behind ready button
        GUI.DrawTexture(new Rect(r.x - 6 * s, r.y - 6 * s, r.width + 12 * s, r.height + 12 * s), _glow, ScaleMode.StretchToFill);

        if (GUI.Button(r, lb, st))
        { _localReady = !_localReady; LobbyManager.Instance?.SendToggleReady(); }
    }

    static void MoveCam(bool right) { var c = FindFirstObjectByType<LobbyCameraController>(); if (c != null) { if (right) c.MoveToShop(); else c.MoveToInventory(); } }

    void ApplyScale(float s)
    {
        int si(int v) => Mathf.RoundToInt(v * s);
        _titleStyle.fontSize = si(18); _titleStyle.padding = new RectOffset(si(8), si(8), si(14), si(4));
        _playStyle.fontSize = si(15); _playStyle.padding = new RectOffset(si(16), si(12), si(10), si(10)); _playStyle.fixedHeight = si(40);
        _subStyle.fontSize = si(14); _subStyle.padding = new RectOffset(si(30), si(8), si(8), si(8)); _subStyle.fixedHeight = si(36);
        _subSelStyle.fontSize = si(14); _subSelStyle.padding = new RectOffset(si(30), si(8), si(8), si(8)); _subSelStyle.fixedHeight = si(36);
        _bottomStyle.fontSize = si(13); _bottomStyle.padding = new RectOffset(si(10), si(10), si(10), si(10)); _bottomStyle.fixedHeight = si(38);
        _qLeave.fontSize = si(12); _qLeave.padding = new RectOffset(si(8), si(8), si(6), si(6)); _qLeave.fixedHeight = si(30);
        _readyStyle.fontSize = si(16); _readyStyle.padding = new RectOffset(si(20), si(20), si(14), si(14)); _readyStyle.fixedWidth = si(160); _readyStyle.fixedHeight = si(48);
        _cancelStyle.fontSize = si(16); _cancelStyle.padding = new RectOffset(si(20), si(20), si(14), si(14)); _cancelStyle.fixedWidth = si(160); _cancelStyle.fixedHeight = si(48);
        _statusStyle.fontSize = si(10);
        _qHead.fontSize = si(14); _qHead.padding = new RectOffset(si(16), si(8), si(10), si(4));
        _qRole.fontSize = si(13); _qRole.padding = new RectOffset(si(16), si(8), si(2), si(6));
        _qPlayer.fontSize = si(12); _qPlayer.padding = new RectOffset(si(16), si(4), si(4), si(4));
    }
}
