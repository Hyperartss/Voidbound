using Unity.Netcode;
using UnityEngine;

public class ControlsHUD : MonoBehaviour
{
    private bool isVisible = true;
    private bool isKiller  = false;
    private bool roleKnown = false;
    private UnityEngine.InputSystem.Keyboard keyboard;

    void Start() => keyboard = UnityEngine.InputSystem.Keyboard.current;

    void Update()
    {
        if (keyboard == null) keyboard = UnityEngine.InputSystem.Keyboard.current;
        if (keyboard != null && keyboard.tabKey.wasPressedThisFrame)
            isVisible = !isVisible;

        if (!roleKnown && NetworkManager.Singleton != null && NetworkManager.Singleton.IsListening)
        {
            isKiller  = NetworkManager.Singleton.IsHost;
            roleKnown = true;
        }
    }

    void OnGUI()
    {
        if (!isVisible || !roleKnown) return;

        int w = Screen.width, h = Screen.height;
        var label = new GUIStyle(GUI.skin.label) { fontSize = 12 };
        var title = new GUIStyle(GUI.skin.label) { fontSize = 13, fontStyle = FontStyle.Bold };
        var box   = GUI.skin.box;

        float panelW = 240f;
        float panelH = isKiller ? 175f : 235f;
        GUILayout.BeginArea(new Rect(w - panelW - 10, h - panelH - 10, panelW, panelH));
        GUILayout.BeginVertical(box);

        if (isKiller)
        {
            GUILayout.Label("── KILLER ──", title);
            GUILayout.Label("Move              WASD", label);
            GUILayout.Label("Look              Mouse", label);
            GUILayout.Label("Attack / Kick Gen  Left Click", label);
            GUILayout.Label("Pick Up Downed    Left Click (near)", label);
            GUILayout.Label("Hook Survivor     Space  (near hook)", label);
            GUILayout.Label("Free Cursor       Escape", label);
        }
        else
        {
            GUILayout.Label("── SURVIVOR ──", title);
            GUILayout.Label("Move              WASD", label);
            GUILayout.Label("Sprint            Left Shift", label);
            GUILayout.Label("Crouch            C", label);
            GUILayout.Label("Look              Mouse", label);
            GUILayout.Label("Repair Gen        Hold Space / E", label);
            GUILayout.Label("Open Exit Gate    Hold Space / E", label);
            GUILayout.Label("Unhook Teammate   Tap E  (near hook)", label);
            GUILayout.Label("Heal Teammate     Hold F  (near injured)", label);
            GUILayout.Label("Struggle (hook)   Space  (2nd stage)", label);
            GUILayout.Label("Free Cursor       Escape", label);
        }

        GUILayout.Space(3);
        GUILayout.Label("[Tab] toggle", label);
        GUILayout.EndVertical();
        GUILayout.EndArea();
    }
}