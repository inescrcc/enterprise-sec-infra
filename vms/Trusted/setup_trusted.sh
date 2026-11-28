#!/bin/bash
sudo systemctl stop NetworkManager
sudo hostnamectl set-hostname trusted.corp.test

sudo ifconfig eth1 10.0.3.10 netmask 255.255.255.0 up
sudo route add -net 10.0.0.0/16 gw 10.0.3.1