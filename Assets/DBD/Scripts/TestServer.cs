using Unity.Netcode;
using UnityEngine;

/// <summary>
/// Simple test UI for host/join. Uses OnGUI (no Input System needed here).
/// Remove or replace with a proper lobby once testing is done.
/// </summary>
public class QuickConnect : MonoBehaviour
{
    private string statusMessage = "";
    private bool hasError = false;

    void Start()
    {
        if (NetworkManager.Singleton == null) return;

        NetworkManager.Singleton.OnClientConnectedCallback += id =>
        {
            statusMessage = $"Client {id} connected.";
            hasError = false;
        };

        NetworkManager.Singleton.OnClientDisconnectCallback += id =>
        {
            statusMessage = $"Client {id} disconnected.";
            hasError = true;
        };
    }

    void OnGUI()
    {
        if (NetworkManager.Singleton == null) return;

        GUILayout.BeginArea(new Rect(10, 10, 250, 220));
        GUILayout.BeginVertical(GUI.skin.box);

        if (!NetworkManager.Singleton.IsListening)
        {
            GUILayout.Label("DBD Clone — Connect");
            GUILayout.Space(4);

            if (GUILayout.Button("Host  (you = Killer)", GUILayout.Height(36)))
            {
                hasError = false;
                statusMessage = "Starting host...";
                NetworkManager.Singleton.StartHost();
            }

            if (GUILayout.Button("Join as Survivor", GUILayout.Height(36)))
            {
                hasError = false;
                statusMessage = "Connecting...";
                NetworkManager.Singleton.StartClient();
            }
        }
        else
        {
            string role = NetworkManager.Singleton.IsHost ? "HOST  (Killer)" : "CLIENT  (Survivor)";
            GUILayout.Label($"Role:      {role}");
            GUILayout.Label($"Client ID: {NetworkManager.Singleton.LocalClientId}");
            GUILayout.Label($"Connected: {NetworkManager.Singleton.ConnectedClientsIds.Count}");

            if (GameManager.Instance != null)
            {
                GUILayout.Label($"Generators: {GameManager.Instance.generatorsRepaired.Value}" +
                                $"/{GameManager.Instance.generatorsNeededToEscape}");
                GUILayout.Label($"Phase: {GameManager.Instance.currentPhase.Value}");
            }

            GUILayout.Space(4);
            if (GUILayout.Button("Disconnect", GUILayout.Height(30)))
            {
                NetworkManager.Singleton.Shutdown();
                statusMessage = "Disconnected.";
                hasError = false;
            }
        }

        if (!string.IsNullOrEmpty(statusMessage))
        {
            GUI.color = hasError ? Color.red : Color.green;
            GUILayout.Label(statusMessage);
            GUI.color = Color.white;
        }

        GUILayout.EndVertical();
        GUILayout.EndArea();
    }
}