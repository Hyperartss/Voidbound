using Unity.Netcode;
using UnityEngine;

public class LobbyBootstrapper : MonoBehaviour
{
    void Awake()
    {
        var nm = GetComponent<NetworkManager>();

        if (GetComponent<NetworkManagerPersist>() == null)
        {
            var persist = gameObject.AddComponent<NetworkManagerPersist>();
            Debug.Log("[LobbyBootstrapper] Added NetworkManagerPersist.");
        }

        if (GetComponent<LobbyStartHandler>() == null)
        {
            gameObject.AddComponent<LobbyStartHandler>();
        }

        if (FindFirstObjectByType<LobbyManager>() == null)
        {
            var lmObj = new GameObject("LobbyManager");
            lmObj.AddComponent<LobbyManager>();
            Debug.Log("[LobbyBootstrapper] Created LobbyManager.");
        }

        if (FindFirstObjectByType<LobbyUI>() == null)
        {
            var uiObj = new GameObject("LobbyUI");
            uiObj.AddComponent<LobbyUI>();
            Debug.Log("[LobbyBootstrapper] Created LobbyUI.");
        }

        if (FindFirstObjectByType<LobbyCameraController>() == null)
        {
            var mainCam = Camera.main;
            if (mainCam != null)
            {
                if (mainCam.GetComponent<LobbyCameraController>() == null)
                    mainCam.gameObject.AddComponent<LobbyCameraController>();
            }
        }
    }
}
