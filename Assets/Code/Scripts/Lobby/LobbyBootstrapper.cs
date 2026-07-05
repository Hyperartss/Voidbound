using Unity.Netcode;
using UnityEngine;

public class LobbyBootstrapper : MonoBehaviour
{
    void Awake()
    {
        var nm = GetComponent<NetworkManager>();

        if (GetComponent<NetworkManagerPersist>() == null)
            gameObject.AddComponent<NetworkManagerPersist>();

        if (GetComponent<LobbyStartHandler>() == null)
            gameObject.AddComponent<LobbyStartHandler>();

        if (FindFirstObjectByType<LobbyManager>() == null)
        {
            var lmObj = new GameObject("LobbyManager");
            lmObj.AddComponent<LobbyManager>();
        }

        if (FindFirstObjectByType<LobbyUI>() == null)
        {
            var uiObj = new GameObject("LobbyUI");
            uiObj.AddComponent<LobbyUI>();
            uiObj.AddComponent<StoreUI>();
            uiObj.AddComponent<LoadoutUI>();
        }

        var cam = FindFirstObjectByType<Camera>();
        if (cam != null)
        {
            cam.tag = "MainCamera";
            if (cam.GetComponent<LobbyCameraController>() == null)
                cam.gameObject.AddComponent<LobbyCameraController>();
        }
    }
}
