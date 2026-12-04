# Remote teleop and goals over LiveKit ROS Portal

Drive and send navigation goals to an MVsim + Nav2 robot from a second machine (or ROS
domain), without exposing DDS across the network, using
[livekit/ros-portal](https://github.com/livekit/ros-portal) (early-access, Apache-2.0).

```
operator (ROS_DOMAIN_ID=7)                              robot (ROS_DOMAIN_ID=0)
 /cmd_vel, /goal_pose  --> ROS Portal --> LiveKit --> ROS Portal --> MVsim + Nav2
 /odom /tf /laser1 /plan <-- ROS Portal <-- LiveKit <-- ROS Portal <--
```

## Status

| Part | Status |
|---|---|
| Portal transport: `/cmd_vel`, `/goal_pose` in; `/odom`, `/tf`, `/tf_static`, `/laser1`, camera video out | Verified on ROS 2 Jazzy, one host, two ROS domains, with MVsim and a separate planner stack (the MRPT navigation stack). Remote goal reached within 0.1 m. |
| Nav2 goals through the portal | **Not yet tested here.** Nav2 listens on the same `/goal_pose`, so it should work unchanged. |
| `/map` | Not forwarded: latched topics are capped at 15 KiB. The operator needs its own copy of the map (see `maps/`). |

## Requirements

- ROS 2 Jazzy (Humble also works; both ends must use the **same** distro, or schema hashes differ).
- This package, MVsim and Nav2 as described in the main README.
- Docker (for the dev LiveKit server and `livekit/ros-portal:<distro>` image).

## Run

1. Start the dev LiveKit server and both portals:

   ```bash
   ./livekit_teleop/run_livekit.sh
   ```

2. Start the robot (ROS domain 0):

   ```bash
   ROS_DOMAIN_ID=0 ros2 launch mvsim_nav2_demos turtlebot_simulation_launch.py
   ```

3. From the operator side (domain 7):

   ```bash
   export ROS_DOMAIN_ID=7
   export FASTRTPS_DEFAULT_PROFILES_FILE=$PWD/livekit_teleop/fastdds_udp.xml   # see notes
   ros2 topic pub -r 10 /cmd_vel geometry_msgs/msg/Twist '{linear: {x: 0.3}}'
   ros2 topic pub --once /goal_pose geometry_msgs/msg/PoseStamped \
     '{header: {frame_id: map}, pose: {position: {x: 1.0, y: 0.0}, orientation: {w: 1.0}}}'
   ```

## Notes and gotchas

- **`--enable_participant_data_blob` is required** on the LiveKit server (beta feature). Without
  it ROS Portal logs `data blob not enabled` and only video and latched topics work. LiveKit
  Cloud users must ask LiveKit to enable it.
- **Host `ros2` CLI and Docker:** with the default Fast DDS shared-memory transport, the
  host cannot receive data published from a container. `fastdds_udp.xml` forces UDP.
- **`/cmd_vel` conflicts:** Nav2's velocity smoother also publishes `/cmd_vel`. Do not teleop
  while a navigation goal is active.
- `livekit_dev_token.py` mints tokens for `livekit-server --dev` keys only. In production use a token
  endpoint (`LIVEKIT_TOKEN_ENDPOINT`) and never ship the dev keys.
- Rates are throttled (`max_rate_hz`); raise them in the YAML if you need more.

Stop everything with `docker rm -f lk-server portal-robot portal-operator`.
