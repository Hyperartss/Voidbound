using Unity.Netcode;
using UnityEngine;

public class NetworkManagerPersist : MonoBehaviour
{
    void Awake()
    {
        var nm = GetComponent<NetworkManager>();
        if (nm == null) return;

        if (NetworkManager.Singleton != null && NetworkManager.Singleton != nm)
        {
            Destroy(gameObject);
            return;
        }

        DontDestroyOnLoad(gameObject);
    }
}
