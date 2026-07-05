using System;
using Unity.Netcode;
using Unity.Netcode.Components;
using UnityEngine;
using UnityEngine.InputSystem;

/// <summary>
/// DBD-accurate killer controls:
///   WASD        — move
///   Mouse       — look (first person)
///   Left Click  — attack swing (hits survivors, kicks generators)
///   Space       — pick up downed survivor / hook survivor (when near hook)
///   Escape      — free cursor
/// </summary>
[RequireComponent(typeof(CharacterController), typeof(NetworkObject))]
public class KillerController : NetworkBehaviour
{
    [Header("Movement")]
    public float moveSpeed           = 5.2f;
    public float carrySpeedMultiplier = 0.75f;
    public float gravity             = -20f;
    public float mouseSensitivity    = 0.08f;

    [Header("Attack")]
    public float attackRange   = 2.5f;
    public float attackAngle   = 70f;
    public float attackCooldown = 3f;

    [Header("Hook")]
    public float hookRange = 3.5f;

    [Header("Carry — Shoulder Mount")]
    [Tooltip("Create an empty child on your killer at shoulder/collarbone height. Assign it here.")]
    public Transform shoulderMountPoint;
    [Tooltip("Offset from shoulder mount so survivor sits correctly")]
    public Vector3 carryOffset = new Vector3(0.4f, 0f, 0.3f);

    [Header("First Person Camera")]
    [Tooltip("Empty child at eye level on the killer. Assign it here.")]
    public Transform firstPersonCameraMount;
    public float fieldOfView = 90f;

    // ── Network State ──
    public NetworkVariable<bool> isCarrying = new NetworkVariable<bool>(
        false, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<KillerAction> currentAction = new NetworkVariable<KillerAction>(
        KillerAction.None, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Server);

    public NetworkVariable<Vector3> networkVelocity = new NetworkVariable<Vector3>(
        Vector3.zero, NetworkVariableReadPermission.Everyone, NetworkVariableWritePermission.Owner);

    public enum KillerAction { None, Attacking, Carrying, Hooking, Kicking }

    // ── Animation Events (KillerAnimator subscribes) ──
    public event Action OnAttackSwing;
    public event Action OnPickUp;
    public event Action OnHookAction;
    public event Action OnGenKick;

    // ── Private ──
    private CharacterController cc;
    private Camera mainCam;
    private Vector3 velocity;
    private Keyboard keyboard;
    private Mouse mouse;
    private NetworkObject carriedNetObj;
    private Transform carryAnchor; // runtime anchor built from shoulderMountPoint
    private float lastAttackTime = -999f;
    private float fpYaw, fpPitch;
    private const float FPMinPitch = -70f;
    private const float FPMaxPitch = 70f;
    private bool _groundSnapped;

    void Awake()
    {
        cc = GetComponent<CharacterController>();

        // Auto-create shoulder mount if not set in inspector
        if (shoulderMountPoint == null)
        {
            var g = new GameObject("ShoulderMount");
            g.transform.SetParent(transform);
            g.transform.localPosition = new Vector3(0.4f, 1.5f, 0.2f);
            shoulderMountPoint = g.transform;
        }

        // Build carry anchor as child of shoulder mount
        var anchor = new GameObject("CarryAnchor");
        anchor.transform.SetParent(shoulderMountPoint);
        anchor.transform.localPosition = carryOffset;
        anchor.transform.localRotation = Quaternion.identity;
        carryAnchor = anchor.transform;

        // Auto-create FP camera mount if not set
        if (firstPersonCameraMount == null)
        {
            var m = new GameObject("FP_CameraMount");
            m.transform.SetParent(transform);
            m.transform.localPosition = new Vector3(0f, 1.75f, 0.1f);
            firstPersonCameraMount = m.transform;
        }
    }

    public override void OnNetworkSpawn()
    {
        _groundSnapped = !IsOwner || cc == null;
        if (!IsOwner) return;

        keyboard = Keyboard.current;
        mouse    = Mouse.current;
        mainCam  = Camera.main;

        if (mainCam != null)
        {
            // Disable third-person cam controller — killer uses FP
            var tp = mainCam.GetComponent<CameraController>();
            if (tp != null) tp.enabled = false;

            mainCam.transform.SetParent(firstPersonCameraMount);
            mainCam.transform.localPosition = Vector3.zero;
            mainCam.transform.localRotation = Quaternion.identity;
            mainCam.fieldOfView = fieldOfView;
        }

        Cursor.lockState = CursorLockMode.Locked;
        Cursor.visible   = false;
        Debug.Log("[Killer] Spawned — First Person enabled.");
    }

    public override void OnNetworkDespawn()
    {
        if (IsOwner && mainCam != null)
            mainCam.transform.SetParent(null);
    }

    void Update()
    {
        if (IsOwner)
        {
            if (keyboard == null) keyboard = Keyboard.current;
            if (mouse    == null) mouse    = Mouse.current;
            if (keyboard == null || mouse == null) return;

            HandleCursorLock();
            HandleFirstPersonLook();
            HandleMovement();
            HandleAttackOrPickup();   // Left Click
            HandleHookOrDrop();       // Space (near hook = hook, else = nothing)
        }
        UpdateCarryPosition();
    }

    // ────────────────────────────────────────────────────
    // Cursor
    // ────────────────────────────────────────────────────

    void HandleCursorLock()
    {
        if (keyboard.escapeKey.wasPressedThisFrame)
        {
            Cursor.lockState = CursorLockMode.None;
            Cursor.visible   = true;
        }
        if (!keyboard.escapeKey.isPressed && mouse.leftButton.wasPressedThisFrame
            && Cursor.lockState != CursorLockMode.Locked)
        {
            Cursor.lockState = CursorLockMode.Locked;
            Cursor.visible   = false;
        }
    }

    // ────────────────────────────────────────────────────
    // Look
    // ────────────────────────────────────────────────────

    void HandleFirstPersonLook()
    {
        if (Cursor.lockState != CursorLockMode.Locked) return;

        Vector2 delta = mouse.delta.ReadValue();
        fpYaw   += delta.x * mouseSensitivity;
        fpPitch -= delta.y * mouseSensitivity;
        fpPitch  = Mathf.Clamp(fpPitch, FPMinPitch, FPMaxPitch);

        transform.rotation = Quaternion.Euler(0f, fpYaw, 0f);
        firstPersonCameraMount.localRotation = Quaternion.Euler(fpPitch, 0f, 0f);
    }

    // ────────────────────────────────────────────────────
    // Movement
    // ────────────────────────────────────────────────────

    void HandleMovement()
    {
        float x = 0f, z = 0f;
        if (keyboard.aKey.isPressed || keyboard.leftArrowKey.isPressed)  x = -1f;
        if (keyboard.dKey.isPressed || keyboard.rightArrowKey.isPressed) x =  1f;
        if (keyboard.sKey.isPressed || keyboard.downArrowKey.isPressed)  z = -1f;
        if (keyboard.wKey.isPressed || keyboard.upArrowKey.isPressed)    z =  1f;

        float speed = isCarrying.Value ? moveSpeed * carrySpeedMultiplier : moveSpeed;
        Vector3 move = Vector3.ClampMagnitude(transform.right * x + transform.forward * z, 1f);

        if (!_groundSnapped)
        {
            _groundSnapped = true;
            Vector3 rayOrigin = transform.position + Vector3.up * cc.height;
            if (Physics.Raycast(rayOrigin, Vector3.down,
                out var snapHit, 5f + cc.height, -1, QueryTriggerInteraction.Ignore))
            {
                float bottomY = cc.transform.position.y - cc.height * 0.5f + cc.skinWidth;
                if (snapHit.point.y > bottomY)
                    cc.Move(Vector3.down * (snapHit.point.y - bottomY));
            }
        }

        if (cc.isGrounded && velocity.y < 0f) velocity.y = -2f;
        velocity.y += gravity * Time.deltaTime;
        cc.Move((move * speed + velocity) * Time.deltaTime);

        networkVelocity.Value = new Vector3(cc.velocity.x, 0f, cc.velocity.z);
    }

    // ────────────────────────────────────────────────────
    // Left Click — Attack (no carry) OR Pick Up (downed survivor)
    // ────────────────────────────────────────────────────

    void HandleAttackOrPickup()
    {
        if (!mouse.leftButton.wasPressedThisFrame) return;
        if (Cursor.lockState != CursorLockMode.Locked) return;

        if (isCarrying.Value) return; // can't attack while carrying

        if (Time.time - lastAttackTime < attackCooldown) return;
        lastAttackTime = Time.time;

        AttackServerRpc(transform.position, transform.forward);
    }

    [ServerRpc]
    void AttackServerRpc(Vector3 origin, Vector3 forward)
    {
        bool hitSomething = false;

        Collider[] hits = Physics.OverlapSphere(origin, attackRange);

        // Priority 1: survivors
        foreach (var hit in hits)
        {
            if (!hit.TryGetComponent<SurvivorController>(out var surv)) continue;
            if (surv.state.Value == SurvivorController.SurvivorState.Dead
             || surv.state.Value == SurvivorController.SurvivorState.Escaped
             || surv.state.Value == SurvivorController.SurvivorState.Hooked) continue;

            Vector3 dir = (hit.transform.position - origin).normalized;
            if (Vector3.Angle(forward, dir) > attackAngle) continue;

            if (surv.state.Value == SurvivorController.SurvivorState.Dying)
            {
                // Pick up downed survivor — goes to shoulder
                PickUpSurvivorServerRpc(surv.NetworkObject.NetworkObjectId);
            }
            else
            {
                surv.HitServerRpc();
                AttackHitClientRpc();
            }
            hitSomething = true;
            break;
        }

        // Priority 2: generator kick (only if no survivor hit)
        if (!hitSomething)
        {
            foreach (var hit in hits)
            {
                if (!hit.TryGetComponent<GeneratorController>(out var gen)) continue;
                Vector3 dir = (hit.transform.position - origin).normalized;
                if (Vector3.Angle(forward, dir) > attackAngle) continue;
                gen.KickServerRpc();
                GenKickClientRpc();
                break;
            }
        }

        // Always fire swing anim even on miss
        AttackSwingClientRpc();
    }

    [ClientRpc] void AttackSwingClientRpc() => OnAttackSwing?.Invoke();
    [ClientRpc] void AttackHitClientRpc()   { } // placeholder for hit VFX/sound
    [ClientRpc] void GenKickClientRpc()     => OnGenKick?.Invoke();

    // ────────────────────────────────────────────────────
    // Pick Up Survivor — onto shoulder
    // ────────────────────────────────────────────────────

    [ServerRpc]
    void PickUpSurvivorServerRpc(ulong survivorNetId)
    {
        if (isCarrying.Value) return;
        if (!NetworkManager.Singleton.SpawnManager.SpawnedObjects
            .TryGetValue(survivorNetId, out var netObj)) return;

        if (netObj.TryGetComponent<CharacterController>(out var sCC)) sCC.enabled = false;
        if (netObj.TryGetComponent<NetworkTransform>(out var nt))     nt.enabled  = false;

        carriedNetObj     = netObj;
        isCarrying.Value  = true;
        currentAction.Value = KillerAction.Carrying;

        if (netObj.TryGetComponent<SurvivorController>(out var surv))
            surv.SetCarried(true);

        PickUpClientRpc(survivorNetId);
    }

    [ClientRpc]
    void PickUpClientRpc(ulong survivorNetId)
    {
        if (NetworkManager.Singleton.SpawnManager.SpawnedObjects
            .TryGetValue(survivorNetId, out var netObj))
            carriedNetObj = netObj;

        OnPickUp?.Invoke();
    }

    void UpdateCarryPosition()
    {
        // All clients drive position from local carryAnchor (child of killer's transform)
        if (!isCarrying.Value || carriedNetObj == null || carryAnchor == null) return;

        carriedNetObj.transform.position = carryAnchor.position;
        // Survivor faces same direction as killer but rotated to look natural on shoulder
        carriedNetObj.transform.rotation = transform.rotation * Quaternion.Euler(0f, 180f, 15f);
    }

    // ────────────────────────────────────────────────────
    // Space — Hook survivor (if carrying + near hook)
    // ────────────────────────────────────────────────────

    void HandleHookOrDrop()
    {
        if (!keyboard.spaceKey.wasPressedThisFrame) return;
        if (!isCarrying.Value || carriedNetObj == null) return;
        HookNearestServerRpc(transform.position);
    }

    [ServerRpc]
    void HookNearestServerRpc(Vector3 killerPos)
    {
        if (!isCarrying.Value || carriedNetObj == null) return;

        var nearest = FindNearestAvailableHook(killerPos);
        if (nearest == null)
        {
            Debug.Log("[Killer] No available hook nearby.");
            return;
        }

        float dist = Vector3.Distance(killerPos, nearest.transform.position);
        if (dist > hookRange)
        {
            Debug.Log($"[Killer] Nearest hook too far ({dist:F1}m). Walk closer.");
            return;
        }

        nearest.HookSurvivorServerRpc(carriedNetObj.NetworkObjectId);
        carriedNetObj       = null;
        isCarrying.Value    = false;
        currentAction.Value = KillerAction.Hooking;

        HookActionClientRpc();
    }

    [ClientRpc]
    void HookActionClientRpc()
    {
        OnHookAction?.Invoke();
        currentAction.Value = KillerAction.None; // reset locally handled by server too
    }

    HookController FindNearestAvailableHook(Vector3 from)
    {
        var hooks = FindObjectsByType<HookController>(FindObjectsSortMode.None);
        HookController best = null;
        float bestDist = float.MaxValue;
        foreach (var h in hooks)
        {
            if (h.isOccupied.Value) continue;
            float d = Vector3.Distance(from, h.transform.position);
            if (d < bestDist) { bestDist = d; best = h; }
        }
        return best;
    }
}