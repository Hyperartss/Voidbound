using UnityEngine;

[CreateAssetMenu(menuName = "Voidbound/Killer", fileName = "NewKiller")]
public class KillerData : CharacterData
{
    [Header("Killer Stats")]
    [Tooltip("Movement speed in units/sec while walking")]
    public float moveSpeed = 5.2f;
    [Tooltip("Speed multiplier while carrying a survivor")]
    public float carrySpeedMultiplier = 0.75f;
    [Tooltip("Radius in units at which survivors hear the heartbeat")]
    public float terrorRadius = 32f;
    [Tooltip("Max distance for a successful basic attack")]
    public float attackRange = 2.5f;
    [Tooltip("Attack hitbox angle in degrees")]
    public float attackAngle = 70f;
    [Tooltip("Time in seconds between attacks")]
    public float attackCooldown = 3f;
    [Tooltip("Max distance to hook a carried survivor")]
    public float hookRange = 3.5f;

    [Header("First Person")]
    [Tooltip("Camera local position offset for first-person view")]
    public Vector3 cameraPosition = new Vector3(0f, 1.75f, 0.1f);
    [Tooltip("Camera vertical field of view")]
    public float fieldOfView = 90f;

    [Header("Power")]
    [Tooltip("Name of this killer's special ability (e.g. 'Chaos Rift')")]
    public string powerName;
    [Tooltip("Description of how the power works"), TextArea(2, 5)]
    public string powerDescription;
    [Tooltip("Cooldown in seconds after using the power")]
    public float powerCooldown;
}
