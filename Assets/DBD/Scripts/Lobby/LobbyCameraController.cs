using UnityEngine;

public class LobbyCameraController : MonoBehaviour
{
    [Header("Camera Targets (assign empty GameObjects in the scene)")]
    public Transform mainMenuTarget;
    public Transform storeTarget;
    public Transform characterSelectTarget;

    [Header("Settings")]
    public float moveSpeed = 3f;
    public float rotateSpeed = 3f;

    private Transform _target;
    private Camera _cam;

    void Start()
    {
        _cam = GetComponent<Camera>();
        if (mainMenuTarget != null)
            SnapTo(mainMenuTarget);
    }

    void Update()
    {
        if (_target == null) return;
        _cam.transform.position = Vector3.Lerp(_cam.transform.position, _target.position, Time.deltaTime * moveSpeed);
        _cam.transform.rotation = Quaternion.Lerp(_cam.transform.rotation, _target.rotation, Time.deltaTime * rotateSpeed);
    }

    public void MoveToMainMenu() => _target = mainMenuTarget;
    public void MoveToStore() => _target = storeTarget;
    public void MoveToCharacterSelect() => _target = characterSelectTarget;

    void SnapTo(Transform t)
    {
        _cam.transform.position = t.position;
        _cam.transform.rotation = t.rotation;
    }
}
