using Unity.Netcode;
using Unity.Netcode.Components;
using UnityEngine;

/// <summary>
/// Full survivor animation driver.
/// Uses NetworkAnimator for trigger replication across all clients.
/// Bools/floats are driven from NetworkVariables every frame — no extra sync needed.
///
/// Required Animator Parameters:
///   Float   Speed           — 0=idle, 0.5=walk, 1=sprint
///   Bool    IsInjured       — limping movement
///   Bool    IsCrouching     — crouched walk/idle
///   Bool    IsCrawling      — downed/dying crawl
///   Bool    IsHooked        — hanging on hook
///   Bool    IsBeingCarried  — on killer shoulder
///   Bool    IsRepairing     — fixing generator
///   Bool    IsHealing       — healing teammate
///   Bool    IsUnhooking     — unhooking teammate
///   Trigger Hit             — hit reaction (healthy → injured, or injured → downed)
///   Trigger Unhooked        — stagger after unhook
///   Trigger PickedUp        — being lifted by killer
/// </summary>
[RequireComponent(typeof(SurvivorController))]
public class SurvivorAnimator : NetworkBehaviour
{
    [Header("Components")]
    public Animator animator;
    public NetworkAnimator networkAnimator;

    [Header("Parameter Names — must match your Animator exactly")]
    public string speedParam       = "Speed";
    public string injuredParam     = "IsInjured";
    public string crouchParam      = "IsCrouching";
    public string crawlingParam    = "IsCrawling";
    public string hookedParam      = "IsHooked";
    public string carriedParam     = "IsBeingCarried";
    public string repairingParam   = "IsRepairing";
    public string healingParam     = "IsHealing";
    public string unhookingParam   = "IsUnhooking";
    public string hitTrigger       = "Hit";
    public string unhookTrigger    = "Unhooked";
    public string pickedUpTrigger  = "PickedUp";

    [Header("Smoothing")]
    public float speedSmoothTime = 0.08f;

    private SurvivorController survivor;
    private float smoothSpeed;
    private float speedVelocity;

    void Awake()
    {
        survivor = GetComponent<SurvivorController>();

        if (animator == null)
            animator = GetComponentInChildren<Animator>();

        if (networkAnimator == null)
            networkAnimator = GetComponent<NetworkAnimator>();

        if (animator == null)       Debug.LogWarning("[SurvivorAnimator] No Animator found!");
        if (networkAnimator == null) Debug.LogWarning("[SurvivorAnimator] No NetworkAnimator — triggers won't sync!");
    }

    public override void OnNetworkSpawn()
    {
        survivor.state.OnValueChanged          += OnStateChanged;
        survivor.isRepairing.OnValueChanged    += (p, n) => SetBool(repairingParam, n);
        survivor.isHealing.OnValueChanged      += (p, n) => SetBool(healingParam, n);
        survivor.isUnhooking.OnValueChanged    += (p, n) => SetBool(unhookingParam, n);
        survivor.isCrouching.OnValueChanged    += (p, n) => SetBool(crouchParam, n);
        survivor.isBeingCarried.OnValueChanged += OnCarriedChanged;
    }

    public override void OnNetworkDespawn()
    {
        survivor.state.OnValueChanged          -= OnStateChanged;
        survivor.isBeingCarried.OnValueChanged -= OnCarriedChanged;
    }

    void Update()
    {
        if (animator == null) return;

        // Speed — networkVelocity is owner-written and synced, works on all clients
        float speed      = survivor.networkVelocity.Value.magnitude;
        float normalized = Mathf.Clamp01(speed / survivor.sprintSpeed);
        smoothSpeed = Mathf.SmoothDamp(smoothSpeed, normalized, ref speedVelocity, speedSmoothTime);
        SetFloat(speedParam, smoothSpeed);

        // State bools — driven from synced NetworkVariables
        var s = survivor.state.Value;
        SetBool(injuredParam,  s == SurvivorController.SurvivorState.Injured);
        SetBool(crawlingParam, s == SurvivorController.SurvivorState.Dying);
        SetBool(hookedParam,   s == SurvivorController.SurvivorState.Hooked);
    }

    void OnStateChanged(SurvivorController.SurvivorState prev, SurvivorController.SurvivorState next)
    {
        if (animator == null) return;

        bool gotHit = (next == SurvivorController.SurvivorState.Injured && prev == SurvivorController.SurvivorState.Alive)
                   || (next == SurvivorController.SurvivorState.Dying);
        if (gotHit) FireTrigger(hitTrigger);

        bool wasUnhooked = next == SurvivorController.SurvivorState.Injured
                        && prev == SurvivorController.SurvivorState.Hooked;
        if (wasUnhooked) FireTrigger(unhookTrigger);

        bool wasUnhookedHealthy = next == SurvivorController.SurvivorState.Alive
                               && prev == SurvivorController.SurvivorState.Hooked;
        if (wasUnhookedHealthy) FireTrigger(unhookTrigger);
    }

    void OnCarriedChanged(bool prev, bool next)
    {
        SetBool(carriedParam, next);
        if (next) FireTrigger(pickedUpTrigger); // picked up by killer
    }

    // ── Helpers ──

    void FireTrigger(string name)
    {
        if (!HasParam(name)) return;
        if (networkAnimator != null && IsOwner)
            networkAnimator.SetTrigger(name);   // syncs to all clients
        else if (networkAnimator == null)
            animator.SetTrigger(name);
    }

    void SetFloat(string name, float val) { if (HasParam(name)) animator.SetFloat(name, val); }
    void SetBool(string name, bool val)   { if (HasParam(name)) animator.SetBool(name, val); }

    bool HasParam(string name)
    {
        if (animator == null) return false;
        foreach (var p in animator.parameters)
            if (p.name == name) return true;
        return false;
    }
}