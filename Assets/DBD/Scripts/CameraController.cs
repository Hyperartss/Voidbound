using Unity.Netcode;
using UnityEngine;
using UnityEngine.InputSystem;

/// <summary>
/// Third-person follow camera — New Input System.
/// Attach to Main Camera. Auto-finds local player after spawn.
/// Escape = free cursor. Click game window = re-lock.
/// </summary>
public class CameraController : MonoBehaviour
{
    [Header("Follow Settings")]
    public float followDistance = 6f;
    public float followHeight   = 2f;
    public float followSmoothing = 10f;

    [Header("Mouse Sensitivity")]
    [Range(0.01f, 1f)]
    public float mouseSensitivity = 0.08f;  // Much lower default — feels like DBD
    public float minPitch = -20f;
    public float maxPitch =  60f;

    [Header("Collision")]
    public float collisionRadius = 0.3f;
    public LayerMask collisionMask;

    private Transform target;
    private float yaw   = 0f;
    private float pitch = 15f;
    private float currentDistance;
    private bool  cursorLocked = false;
    private float searchTimer  = 0f;
    private const float SearchInterval = 0.5f;

    private Mouse    mouse;
    private Keyboard keyboard;

    void Start()
    {
        currentDistance = followDistance;
        mouse    = Mouse.current;
        keyboard = Keyboard.current;
    }

    void Update()
    {
        if (mouse    == null) mouse    = Mouse.current;
        if (keyboard == null) keyboard = Keyboard.current;
        HandleCursorLock();
    }

    void LateUpdate()
    {
        if (target == null)
        {
            searchTimer -= Time.deltaTime;
            if (searchTimer <= 0f) { searchTimer = SearchInterval; FindLocalPlayer(); }
            return;
        }

        if (!cursorLocked || mouse == null) return;

        Vector2 delta = mouse.delta.ReadValue();
        yaw   += delta.x * mouseSensitivity;
        pitch -= delta.y * mouseSensitivity;
        pitch  = Mathf.Clamp(pitch, minPitch, maxPitch);

        Quaternion rotation = Quaternion.Euler(pitch, yaw, 0f);
        Vector3    pivot    = target.position + Vector3.up * followHeight;
        Vector3    dir      = rotation * Vector3.back;

        float targetDist = followDistance;
        if (Physics.SphereCast(pivot, collisionRadius, dir, out RaycastHit hit, followDistance, collisionMask))
            targetDist = Mathf.Clamp(hit.distance - 0.1f, 0.5f, followDistance);

        currentDistance = Mathf.Lerp(currentDistance, targetDist, followSmoothing * Time.deltaTime);

        transform.position = pivot + dir * currentDistance;
        transform.LookAt(pivot);
    }

    void HandleCursorLock()
    {
        if (keyboard == null || mouse == null) return;

        if (keyboard.escapeKey.wasPressedThisFrame)
            SetCursorFree(true);

        if (!cursorLocked && mouse.leftButton.wasPressedThisFrame && target != null)
            SetCursorFree(false);
    }

    void FindLocalPlayer()
    {
        if (NetworkManager.Singleton == null || !NetworkManager.Singleton.IsListening) return;

        foreach (var netObj in FindObjectsByType<NetworkObject>(FindObjectsSortMode.None))
        {
            if (!netObj.IsOwner) continue;
            if (netObj.GetComponent<SurvivorController>() != null
             || netObj.GetComponent<KillerController>()   != null)
            {
                target = netObj.transform;
                Debug.Log($"[Camera] Locked onto: {netObj.gameObject.name}");
                SetCursorFree(false);
                return;
            }
        }
    }

    public void SetCursorFree(bool free)
    {
        cursorLocked      = !free;
        Cursor.lockState  = free ? CursorLockMode.None : CursorLockMode.Locked;
        Cursor.visible    = free;
    }
}