# gridpane-turn-off-http3
Bash script that disables HTTP/3 across all websites installed on your Gridpane server.

# Disable HTTP/3 on GridPane (Nginx) VPS  
### VM6 Networks Ltd

This small bash tool allows you to safely disable **HTTP/3 / QUIC** and remove the **Alt-Svc header** on servers running **GridPane with Nginx**.

It was created by **VM6 Networks Ltd** after troubleshooting several customer environments where browsers intermittently switched from HTTP/2 to HTTP/3, causing unreliable page loads.

The script provides a quick and repeatable way to disable HTTP/3 across one or more sites without manually editing multiple Nginx configuration files.

---

## About VM6 Networks

VM6 Networks provides high performance **UK VPS hosting** designed for developers, agencies and businesses running WordPress or custom applications.

Our VPS infrastructure includes:

• UK based datacenter infrastructure  
• AMD Ryzen powered nodes (including Ryzen 9950X)  
• NVMe SSD storage  
• High performance networking  
• Full root access  
• Ideal for GridPane, WordPress and WooCommerce  

You can learn more here:

https://www.vm6.co.uk/uk-vps-hosting

---

## Why disable HTTP/3?

GridPane ships with a custom Nginx stack where **HTTP/3 support is compiled into Nginx and enabled by default**.

When a site advertises HTTP/3, the server sends a header like this:

```
Alt-Svc: h3=":443"; ma=86400
```

This tells browsers that they can upgrade the connection from **HTTP/2 to HTTP/3 using QUIC**.

In some environments this behaviour can cause:

• intermittent page loading  
• asset failures when QUIC negotiation fails  
• inconsistent behaviour between IPv4 and IPv6  
• connection retries in browsers  
• sites loading correctly sometimes but failing on refresh

Removing the Alt-Svc header stops browsers attempting HTTP/3 and keeps the connection on **HTTP/2**, which is often more stable.

---

## What the script does

The script safely disables HTTP/3 by:

• Commenting out HTTP/3 related directives such as:

```
listen 443 quic;
listen [::]:443 quic;
http3 on;
quic_retry on;
quic_gso on;
```

• Removing the Alt-Svc header:

```
Alt-Svc h3=":443"
```

• Backing up any configuration file it edits  
• Testing the Nginx configuration before reloading  
• Reloading Nginx safely  
• Verifying that HTTP/3 is no longer being advertised

Backups are stored automatically under:

```
/root/vm6-http3-backups/
```

Each run creates a timestamped backup folder.

---

## Supported environments

This tool is designed for servers running:

• GridPane  
• Nginx  
• Ubuntu based VPS servers  

It works well in environments such as:

• WordPress VPS hosting  
• WooCommerce hosting  
• agency hosting platforms  
• developer VPS environments  
• high performance UK VPS servers

---

## Installation

Download the script to your server:

```
wget https://raw.githubusercontent.com/vm6networks/gridpane-disable-http3/main/vm6-disable-http3-gridpane.sh
```

Make it executable:

```
chmod +x vm6-disable-http3-gridpane.sh
```

Optionally install it globally:

```
mv vm6-disable-http3-gridpane.sh /usr/local/bin/
```

---

## Usage

### List detected sites

```
vm6-disable-http3-gridpane.sh --list
```

---

### Disable HTTP/3 for one domain

```
vm6-disable-http3-gridpane.sh --domain example.com
```

---

### Disable HTTP/3 for multiple domains

```
vm6-disable-http3-gridpane.sh --domain site1.com --domain site2.com
```

---

### Disable HTTP/3 for all detected sites

```
vm6-disable-http3-gridpane.sh --all
```

---

## Verifying the change

After running the script you can check that HTTP/3 is no longer being advertised.

Run:

```
curl -I https://example.com
```

A successful result will **not include an Alt-Svc header**.

Example:

```
HTTP/2 200
server: nginx
content-type: text/html
```

If the header is gone, browsers will stop attempting HTTP/3 connections.

---

## Restoring changes

All modified files are backed up automatically.

Backups are stored in:

```
/root/vm6-http3-backups/
```

If needed you can restore the original configuration by copying files back from the backup directory and reloading Nginx.

---

## Typical use cases

This script is particularly useful when:

• migrating WordPress sites between GridPane servers  
• disabling QUIC for troubleshooting  
• resolving HTTP/3 related browser errors  
• standardising HTTP/2 behaviour across servers  

It allows system administrators to apply the fix across multiple sites quickly.

---

## Recommended hosting for GridPane

For best performance when running GridPane servers we recommend using a VPS with modern CPU architecture and fast NVMe storage.

VM6 Networks provides VPS infrastructure specifically designed for:

• WordPress hosting  
• WooCommerce stores  
• high traffic websites  
• agencies managing multiple client sites

More information:

https://www.vm6.co.uk/uk-vps-hosting

---

## Support

If you need help with server optimisation or GridPane environments you can contact VM6 Networks here:

Website  
https://www.vm6.co.uk

Client area  
https://www.vm6.co.uk/manager

---

## License

MIT License

---

## Author

VM6 Networks Ltd  
UK Hosting Infrastructure Provider

https://www.vm6.co.uk
