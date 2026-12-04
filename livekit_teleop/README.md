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
| Portal transport: `/cmd_vel`, `/goal_pose` in; `/odom`, `/tf`, `/tf_static`, `/laser1`, camera video out | Verified on ROS 2 Jazzy, one host, two ROS domains. |
| Nav2 goals through the portal (`turtlebot_simulation_launch.py`) | Verified on Jazzy with the changes under [Jazzy notes](#jazzy-notes): a `/goal_pose` sent from the operator domain made Nav2 navigate and log `Goal succeeded`. |
| Direct `/cmd_vel` teleop with Nav2 running, and the camera video | Teleop verified with MVsim and a separate planner stack, **not** with Nav2 running. Camera video verified in the same setup, not in the Nav2 world. |
| `/map` | Not forwarded: latched topics are capped at 15 KiB. The operator needs its own copy of the map (see `maps/`). |

## Requirements

- ROS 2 Jazzy (Humble also works; both ends must use the **same** distro, or schema hashes differ).
- This package, MVsim and Nav2 as described in the main README.
- Docker (for the dev LiveKit server and `livekit/ros-portal:<distro>` image).

## Run (single host, two ROS domains)

This launcher is a dev setup that runs the LiveKit server and **both** portals on one machine
(server URL `ws://127.0.0.1:7880`), with the robot on ROS domain 0 and the operator on domain 7.
It does not by itself connect a second machine; see [Two machines](#two-machines).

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

## Two machines

Not covered by `run_livekit.sh` and not tested here. The idea is: run one LiveKit server both
hosts can reach (LiveKit Cloud or your own), then run `robot_portal.yaml` on the robot host and
`operator_portal.yaml` on the operator host (e.g. with the `livekit/ros-portal` image or the
ROS Portal package), each with `LIVEKIT_URL` set to that server and its own `LIVEKIT_TOKEN`
(distinct identities, same room). See the ROS Portal docs for tokens and token endpoints.

## Jazzy notes

`turtlebot_nav2_params.yaml` targets Humble. To run the Nav2 demo on Jazzy, use a copy of it
with these changes and pass it with `params_file:=...`:

- Plugin names use `::`, not `/`: `nav2_navfn_planner::NavfnPlanner`,
  `nav2_behaviors::Spin`, `::BackUp`, `::Wait`, `::AssistedTeleop`, `::DriveOnHeading`
  (no `<>`).
- Remove the `bt_navigator` `plugin_lib_names` list. Jazzy preloads those plugins, and the
  list fails with `ID [ComputePathToPose] already registered`.
- Launch with `use_sim_time:=True`. If MVsim cannot keep up with real time on your machine
  (it logs `Simulation slower than real time`), a wall-clock Nav2 rejects the stale
  `map -> odom` transform. Closing rviz reduces the load.

```bash
ROS_DOMAIN_ID=0 ros2 launch mvsim_nav2_demos turtlebot_simulation_launch.py \
  params_file:=/path/to/turtlebot_nav2_params_jazzy.yaml use_sim_time:=True
```

## Notes and gotchas

- **`--enable_participant_data_blob` is required** on the LiveKit server (beta feature). Without
  it ROS Portal logs `data blob not enabled` and only video and latched topics work. LiveKit
  Cloud users must ask LiveKit to enable it.
- **Host `ros2` CLI and Docker:** with the default Fast DDS shared-memory transport, host
  `ros2` CLI tools (`topic echo/hz/pub`, `tf2_echo`, ...) did not exchange data with the portal
  containers on **either** domain. Export `fastdds_udp.xml` (as in step 3) in every host shell
  that uses the CLI. In testing, the Nav2 nodes themselves received portal data without it, but
  if you see nodes that discover topics yet get no data, use the profile for them too.
  Adding `--ipc=host` to the `docker run` commands did not fix this in my tests, so the launcher
  does not use it.
- **`/cmd_vel` conflicts:** Nav2's velocity smoother also publishes `/cmd_vel`. Do not teleop
  while a navigation goal is active.
- `livekit_dev_token.py` mints tokens for `livekit-server --dev` keys only. In production use a token
  endpoint (`LIVEKIT_TOKEN_ENDPOINT`) and never ship the dev keys.
- Rates are throttled (`max_rate_hz`); raise them in the YAML if you need more.

Stop everything with `docker rm -f lk-server portal-robot portal-operator`.
