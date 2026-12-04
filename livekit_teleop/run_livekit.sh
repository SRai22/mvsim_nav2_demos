#!/usr/bin/env bash
# Dev-only: LiveKit server + robot portal (ROS domain 0) + operator portal (ROS domain 7),
# all on this host, using Docker. For a real deployment use LiveKit Cloud / your own
# server and a token endpoint instead of livekit_dev_token.py.
set -e; cd "$(dirname "$0")"
ROS_DISTRO=${ROS_DISTRO:-jazzy}; IMG=livekit/ros-portal:$ROS_DISTRO
docker rm -f lk-server portal-robot portal-operator 2>/dev/null || true
# --enable_participant_data_blob is REQUIRED: without it ROS Portal cannot register
# message schemas and only video and latched topics work.
docker run -d --name lk-server --network host livekit/livekit-server:latest \
  --dev --enable_participant_data_blob --bind 127.0.0.1 >/dev/null
sleep 2
run() { # name ros_domain identity config
  docker run -d --name "$1" --network host -e ROS_DOMAIN_ID="$2" \
    -e LIVEKIT_URL=ws://127.0.0.1:7880 -e LIVEKIT_TOKEN="$(./livekit_dev_token.py "$3")" \
    -v "$PWD/$4:/config/p.yaml:ro" "$IMG" \
    ros2 launch ros_portal ros_portal.launch.py config_path:=/config/p.yaml >/dev/null; }
run portal-robot 0 robot robot_portal.yaml
run portal-operator 7 operator operator_portal.yaml
echo "Portals up. Run MVsim + Nav2 with ROS_DOMAIN_ID=0; operator tools with ROS_DOMAIN_ID=7."
echo "Stop: docker rm -f lk-server portal-robot portal-operator"
