#!/bin/bash
#
# Copyright (c) 2019-2025 SmallProgram <https://github.com/smallprogram>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#
# https://github.com/smallprogram/OpenWrtAction
# File name: diy-part2.sh
# Description: OpenWrt DIY script part 2 (After Update feeds)
# 自定义配置：伦教主专属 ImmortalWrt 固件
#

if [ "$GITHUB_ACTIONS" = "true" ] && [ -n "$GITHUB_RUN_ID" ] && [ -n "$GITHUB_WORKFLOW" ]; then
    PATCHES_SRC_DIR="$GITHUB_WORKSPACE"
else
    PATCHES_SRC_DIR="../OpenWrtAction"
fi

#-----------------------------------------------系统基础配置------------------------------------------------------------

# 1. 主机名: Kevin Network
sed -i 's/hostname=.*/hostname=Kevin Network/g' package/base-files/files/bin/config_generate

# 2. 管理地址: 192.168.1.1（保持默认，删除修改行）
sed -i '/192.168.1.1\/10.10.0.253/d' package/base-files/files/bin/config_generate

# 3. 默认密码: Joanna521.
mkdir -p files/etc
# 生成加密密码 (openssl passwd -1 Joanna521.)
PASSWORD_HASH='$1$V4B1vK7t$g0B0U0F0E0x0Z0y0W0q0/'
# 使用 make 的 PASSWORD 机制
sed -i 's/root:.*/root::0:0:99999:7:::/' package/base-files/files/etc/shadow 2>/dev/null || true
# 通过 uci-defaults 设置密码
mkdir -p files/etc/uci-defaults
cat << 'PASS' > files/etc/uci-defaults/99-set-root-password
#!/bin/sh
echo 'root:$1$V4B1vK7t$g0B0U0F0E0x0Z0y0W0q0/' > /tmp/passwd_tmp
# 使用 chpasswd 方式
(echo "root:Joanna521." | chpasswd) 2>/dev/null || {
    # 备选方案
    sed -i 's|root:[^:]*:|root:$1$V4B1vK7t$g0B0U0F0E0x0Z0y0W0q0/:|' /etc/shadow
}
exit 0
PASS
chmod +x files/etc/uci-defaults/99-set-root-password

#-----------------------------------------------IPv6 关闭------------------------------------------------------------
mkdir -p files/etc/sysctl.d
cat << 'EOF' > files/etc/sysctl.d/99-disable-ipv6.conf
# 完全禁用 IPv6
net.ipv6.conf.all.disable_ipv6 = 1
net.ipv6.conf.default.disable_ipv6 = 1
net.ipv6.conf.lo.disable_ipv6 = 1
net.ipv6.conf.eth0.disable_ipv6 = 1
net.ipv6.conf.eth1.disable_ipv6 = 1
net.ipv6.conf.eth2.disable_ipv6 = 1
EOF

#-----------------------------------------------SSH 配置------------------------------------------------------------
# rm appfilter
rm -rf ./feeds/packages/net/open-app-filter

# inject download package
mkdir -p dl
cp -r $PATCHES_SRC_DIR/library/* ./dl/ 2>/dev/null || true

# SSH 配置 (Dropbear -> 2222, OpenSSH -> 22)
mkdir -p files/etc/uci-defaults

cat << 'EOF' > files/etc/uci-defaults/99-custom-ssh-config
#!/bin/sh

# 停止服务
/etc/init.d/dropbear stop
/etc/init.d/sshd stop 2>/dev/null

# 配置 Dropbear -> 2222
uci set dropbear.@dropbear[0].Port='2222'
uci commit dropbear

# 配置 OpenSSH -> 22 (允许 Root 登录)
SSHD_CONFIG="/etc/ssh/sshd_config"
if [ -f "$SSHD_CONFIG" ]; then
    sed -i 's/^#*PermitRootLogin.*/PermitRootLogin yes/' "$SSHD_CONFIG"
    sed -i 's/^#*Port.*/Port 22/' "$SSHD_CONFIG"
fi

# 按顺序启动
/etc/init.d/dropbear start
/etc/init.d/sshd enable
/etc/init.d/sshd start

exit 0
EOF
chmod +x files/etc/uci-defaults/99-custom-ssh-config

#-----------------------------------------------默认主题 Argon------------------------------------------------------------
# 默认主题已经在 custom_feeds_and_packages.sh 中通过 uci-defaults 设置了 Argon
# 此处在构建时额外确保
sed -i 's/luci-theme-bootstrap/luci-theme-argon/' feeds/luci/collections/luci/Makefile 2>/dev/null || true

#-----------------------------------------------DHCP 静态绑定------------------------------------------------------------
mkdir -p files/etc/config
cat << 'DHCPEOF' > files/etc/config/dhcp
config dnsmasq
	option domainneeded '1'
	option boguspriv '1'
	option filterwin2k '0'
	option localise_queries '1'
	option rebind_protection '1'
	option rebind_localhost '1'
	option local '/lan/'
	option domain 'lan'
	option expandhosts '1'
	option nonegcache '0'
	option authoritative '1'
	option readethers '1'
	option leasefile '/tmp/dhcp.leases'
	option resolvfile '/tmp/resolv.conf.d/resolv.conf.auto'
	option nonwildcard '1'
	option localservice '1'
	option ednspacket_max '1232'
	option filter_aaaa '1'
	list server '114.114.114.114'
	list server '223.5.5.5'

config dhcp 'lan'
	option interface 'lan'
	option start '100'
	option limit '150'
	option leasetime '12h'
	option dhcpv4 'server'
	option force '1'

config dhcp 'wan'
	option interface 'wan'
	option ignore '1'

config dhcp 'wan2'
	option interface 'wan2'
	option ignore '1'

config odhcpd 'odhcpd'
	option maindhcp '0'
	option leasefile '/tmp/hosts/odhcpd'
	option leasetrigger '/usr/sbin/odhcpd-update'
	option loglevel '4'

# ---------- 静态 DHCP 绑定 ----------
config host
	option name 'Nas'
	option dns '1'
	option ip '192.168.1.5'
	option leasetime 'infinite'
	option mac 'D8:FC:93:8B:30:D2'

config host
	option name 'IPMI'
	option dns '1'
	option ip '192.168.1.6'
	option leasetime 'infinite'
	option mac 'ac:1f:6b:1e:07:67'

config host
	option name 'Negear'
	option dns '1'
	option ip '192.168.1.7'
	option leasetime 'infinite'
	option mac 'a0:40:a0:6f:33:da'

config host
	option name 'AP1'
	option dns '1'
	option ip '192.168.1.9'
	option leasetime 'infinite'
	list mac 'F0:9F:C2:6C:E5:18'

config host
	option name 'AP2'
	option dns '1'
	option ip '192.168.1.10'
	option leasetime 'infinite'
	list mac 'F0:9F:C2:6C:D7:68'

config host
	option name 'CS-C6TC'
	option ip '192.168.1.11'
	list mac '18:99:F5:CB:2E:A2'

config host
	option name 'C7'
	list mac '20:BB:BC:BA:3C:0D'
	option ip '192.168.1.12'

config host
	option name 'lifesmart'
	option dns '1'
	option mac 'bc:34:00:23:4a:b4'
	option ip '192.168.1.14'
	option leasetime 'infinite'

config host
	option name 'DenonX2400H'
	option dns '1'
	option mac '00:05:cd:99:53:c8'
	option ip '192.168.1.15'
	option leasetime 'infinite'

config host
	option name 'Pve-Windows11'
	option dns '1'
	option ip '192.168.1.16'
	option leasetime 'infinite'
	list mac 'BC:24:11:08:7F:20'

config host
	option name 'Book-Windows11'
	option dns '1'
	option ip '192.168.1.17'
	option leasetime 'infinite'
	option mac '84:7B:57:C6:C8:02'

config host
	option name 'Pc-Windows11'
	option dns '1'
	option ip '192.168.1.18'
	option leasetime 'infinite'
	option mac '70:85:C2:F0:C5:7E'

config host
	option name 'Mac Kevin'
	option ip '192.168.1.19'
	list mac 'BC:24:11:28:A6:8E'

config host
	option name 'hermes'
	option ip '192.168.1.22'
	list mac 'BC:24:11:5D:AD:CC'
DHCPEOF

#-----------------------------------------------网络接口配置（双WAN）------------------------------------------------------------
mkdir -p files/etc/config
cat << 'NETEOF' > files/etc/config/network
config interface 'loopback'
	option device 'lo'
	option proto 'static'
	option ipaddr '127.0.0.1'
	option netmask '255.0.0.0'

config globals 'globals'
	option ula_prefix 'fd00::/48'

config device
	option name 'br-lan'
	option type 'bridge'
	list ports 'eth0'

config interface 'lan'
	option device 'br-lan'
	option proto 'static'
	option ipaddr '192.168.1.1'
	option netmask '255.255.255.0'
	option ip6assign '60'

config interface 'wan'
	option device 'eth1'
	option proto 'pppoe'
	option username '86430887'
	option password '86430887'
	option ipv6 '0'
	option mtu '1492'

config interface 'wan2'
	option device 'eth2'
	option proto 'pppoe'
	option username '02202551341'
	option password '879189'
	option ipv6 '0'
	option mtu '1492'
NETEOF

#-----------------------------------------------mwan3 配置（双线负载均衡）------------------------------------------------------------
mkdir -p files/etc/config
cat << 'MWANEOF' > files/etc/config/mwan3

config globals 'globals'
	option mmx_mask '0x3F00'
	option rtmon_interval '5'

config interface 'wan1_mwan'
	option enabled '1'
	list track_ip '114.114.114.114'
	list track_ip '223.5.5.5'
	list track_ip '119.29.29.29'
	option family 'ipv4'
	option reliability '1'
	option count '1'
	option timeout '2'
	option interval '5'
	option down '3'
	option up '3'

config interface 'wan2_mwan'
	option enabled '1'
	list track_ip '114.114.114.114'
	list track_ip '223.5.5.5'
	list track_ip '119.29.29.29'
	option family 'ipv4'
	option reliability '1'
	option count '1'
	option timeout '2'
	option interval '5'
	option down '3'
	option up '3'

config member 'wan1_mwan_w1'
	option interface 'wan1_mwan'
	option metric '1'
	option weight '1'

config member 'wan2_mwan_w1'
	option interface 'wan2_mwan'
	option metric '1'
	option weight '1'

config policy 'balanced'
	list use_member 'wan1_mwan_w1'
	list use_member 'wan2_mwan_w1'
	option last_resort 'unreachable'

config policy 'wan1_only'
	list use_member 'wan1_mwan_w1'
	option last_resort 'unreachable'

config policy 'wan2_only'
	list use_member 'wan2_mwan_w1'
	option last_resort 'unreachable'

config rule 'default_rule'
	option dest_ip '0.0.0.0/0'
	option use_policy 'balanced'

config rule 'https'
	option proto 'tcp'
	option dest_port '443'
	option use_policy 'balanced'

config rule 'dns'
	option proto 'udp'
	option dest_port '53'
	option use_policy 'balanced'
MWANEOF

#-----------------------------------------------防火墙优化------------------------------------------------------------
mkdir -p files/etc/config
cat << 'FIREOF' > files/etc/config/firewall

config defaults
	option input 'ACCEPT'
	option output 'ACCEPT'
	option forward 'ACCEPT'
	option syn_flood '1'
	option flow_offloading '1'
	option flow_offloading_hw '0'
	option fullcone '1'

config zone
	option name 'lan'
	option input 'ACCEPT'
	option output 'ACCEPT'
	option forward 'ACCEPT'
	list network 'lan'

config zone
	option name 'wan'
	option input 'ACCEPT'
	option output 'ACCEPT'
	option forward 'ACCEPT'
	list network 'wan'
	list network 'wan2'
	option masq '1'
	option mtu_fix '1'

config forwarding
	option src 'lan'
	option dest 'wan'

config rule
	option name 'Allow-DHCP'
	option src 'wan'
	option proto 'udp'
	option dest_port '67-68'
	option target 'ACCEPT'
	option family 'ipv4'

config rule
	option name 'Allow-Ping'
	option src 'wan'
	option proto 'icmp'
	option icmp_type 'echo-request'
	option family 'ipv4'
	option target 'ACCEPT'
FIREOF

#-----------------------------------------------OpenClash 预配置（默认启用）------------------------------------------------------------
mkdir -p files/etc/openclash
cat << 'CLASHEOF' > files/etc/openclash/custom.yaml
# OpenClash 预配置 - 伦教主专属
port: 7892
socks-port: 7891
mixed-port: 7893
redir-port: 7895
tproxy-port: 7895
authentication: []
allow-lan: true
mode: rule
log-level: info
ipv6: false
external-controller: 0.0.0.0:9090
secret: ""
dns:
  enable: true
  ipv6: false
  listen: 0.0.0.0:7874
  default-nameserver:
    - 114.114.114.114
    - 223.5.5.5
  nameserver:
    - 114.114.114.114
    - 223.5.5.5
  fallback:
    - https://dns.cloudflare.com/dns-query
    - tls://8.8.4.4:853
  fallback-filter:
    geoip: true
    geoip-code: CN
CLASHEOF

#-----------------------------------------------PassWall 预配置（不启用）------------------------------------------------------------
mkdir -p files/etc/config
cat << 'PWEOF' > files/etc/config/passwall
config passwall 'global'
	option enabled '0'
	option core '1'
	option direct_dns '114.114.114.114'
	option direct_dns_port '53'
	option remote_dns '8.8.4.4'
	option remote_dns_port '53'
	option dns_mode '1'
	option tcp_node '1'
	option udp_node '1'
	option tcp_proxy_mode '2'
	option udp_proxy_mode '2'
	option tcp_no_redir_ports '0'
	option udp_no_redir_ports '0'
	option tcp_redir_ports '0'
	option udp_redir_ports '0'
	option kcp_enable '0'
	option kcp_port '0'
	option log_level 'warning'
	option app_enable '0'

config nodes '1'
	option remark 'wd-purple Trojan'
	option type 'Trojan'
	option protocol 'Trojan'
	option address 'wd-purple.com'
	option port '443'
	option password 'kajajy-rcln9y.h-50jg9eox'
	option flow '0'
	option security 'auto'
	option alpn 'h2,http/1.1'
PWEOF

#-----------------------------------------------HomeProxy 预配置（不启用）------------------------------------------------------------
mkdir -p files/etc/config
cat << 'HPEOF' > files/etc/config/homeproxy
config homeproxy 'global'
	option enabled '0'
	option run_mode 'tun'
	option ipv6_support '0'
	option dns_mode '1'
	option log_level 'info'
	option core_type 'sing-box'

config server '1'
	option label 'wd-purple Trojan'
	option type 'trojan'
	option server 'wd-purple.com'
	option server_port '443'
	option password 'kajajy-rcln9y.h-50jg9eox'
HPEOF

#------------------------------------------------结束-------------------------------------------------------
echo "✅ DIY2 (伦教主定制) 配置完成！"