#!/bin/bash
# Setup Spring Boot application on vm-private-demo with NAT Gateway and private endpoint testing

# Update system
sudo apt update
sudo apt install -y curl htop default-jdk maven git

# Test internet access via NAT Gateway
echo "Testing internet access..." > /home/azureuser/status.txt
curl -s http://ifconfig.me > /home/azureuser/my-public-ip.txt 2>&1 || echo "No internet" > /home/azureuser/my-public-ip.txt

# Create VM status info
echo "Private VM Status:" > /home/azureuser/vm-info.txt
echo "Hostname: $(hostname)" >> /home/azureuser/vm-info.txt
echo "Private IP: $(hostname -I)" >> /home/azureuser/vm-info.txt
echo "Internet via NAT Gateway IP: $(cat /home/azureuser/my-public-ip.txt)" >> /home/azureuser/vm-info.txt
echo "Storage Account: ${storage_account_name}" >> /home/azureuser/vm-info.txt

# Create Spring Boot application directory
mkdir -p /home/azureuser/spring-boot-app
cd /home/azureuser/spring-boot-app

# Create Maven POM file (using Java 11 for compatibility)
cat > pom.xml << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0"
         xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0 
         http://maven.apache.org/xsd/maven-4.0.0.xsd">
    <modelVersion>4.0.0</modelVersion>
    <parent>
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-starter-parent</artifactId>
        <version>2.7.14</version>
        <relativePath/>
    </parent>
    <groupId>com.azure.demo</groupId>
    <artifactId>azure-networking-demo</artifactId>
    <version>1.0.0</version>
    <name>azure-networking-demo</name>
    <properties>
        <java.version>11</java.version>
        <maven.compiler.source>11</maven.compiler.source>
        <maven.compiler.target>11</maven.compiler.target>
    </properties>
    <dependencies>
        <dependency>
            <groupId>org.springframework.boot</groupId>
            <artifactId>spring-boot-starter-web</artifactId>
        </dependency>
    </dependencies>
    <build>
        <plugins>
            <plugin>
                <groupId>org.springframework.boot</groupId>
                <artifactId>spring-boot-maven-plugin</artifactId>
            </plugin>
        </plugins>
    </build>
</project>
EOF

# Create main application class
mkdir -p src/main/java/com/azure/demo
cat > src/main/java/com/azure/demo/DemoApplication.java << 'EOF'
package com.azure.demo;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

@SpringBootApplication
public class DemoApplication {
    public static void main(String[] args) {
        SpringApplication.run(DemoApplication.class, args);
    }
}
EOF

# Create REST controller with template variables
cat > src/main/java/com/azure/demo/NetworkingController.java << EOFJAVA
package com.azure.demo;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.net.HttpURLConnection;
import java.net.InetAddress;
import java.net.URL;
import java.util.HashMap;
import java.util.Map;

@RestController
public class NetworkingController {
    
    private static final String STORAGE_ACCOUNT_NAME = "${storage_account_name}";
    private static final String CONTAINER_NAME = "${container_name}";
    private static final String VNET_NAME = "${vnet_name}";
    private static final String RESOURCE_GROUP = "${resource_group}";
    
    @GetMapping("/health")
    public Map<String, Object> health() {
        Map<String, Object> response = new HashMap<>();
        response.put("status", "UP");
        response.put("timestamp", System.currentTimeMillis());
        response.put("message", "Hello from Azure Private VM!");
        response.put("service", "azure-networking-demo");
        response.put("storage_account", STORAGE_ACCOUNT_NAME);
        return response;
    }
    
    @GetMapping("/api/vm-info")
    public Map<String, Object> getVmInfo() {
        Map<String, Object> info = new HashMap<>();
        
        try {
            info.put("hostname", java.net.InetAddress.getLocalHost().getHostName());
            info.put("private_ip", java.net.InetAddress.getLocalHost().getHostAddress());
            info.put("vnet", VNET_NAME);
            info.put("resource_group", RESOURCE_GROUP);
            info.put("storage_account", STORAGE_ACCOUNT_NAME);
            info.put("timestamp", System.currentTimeMillis());
            
        } catch (Exception e) {
            info.put("error", e.getMessage());
        }
        
        return info;
    }
    
    @GetMapping("/api/network-test")
    public Map<String, Object> networkTest() {
        Map<String, Object> response = new HashMap<>();
        
        try {
            // Test DNS resolution of storage account
            String storageEndpoint = STORAGE_ACCOUNT_NAME + ".blob.core.windows.net";
            InetAddress address = InetAddress.getByName(storageEndpoint);
            
            response.put("storage_fqdn", storageEndpoint);
            response.put("resolved_ip", address.getHostAddress());
            response.put("dns_resolution", "SUCCESS");
            
            // Check if it's a private IP (10.x.x.x range)
            boolean isPrivate = address.getHostAddress().startsWith("10.");
            response.put("using_private_endpoint", isPrivate);
            response.put("message", "DNS resolution test completed");
            
        } catch (Exception e) {
            response.put("dns_resolution", "FAILED");
            response.put("error", e.getMessage());
        }
        
        return response;
    }
    
    @GetMapping("/api/storage-test")
    public Map<String, Object> storageTest() {
        Map<String, Object> response = new HashMap<>();
        
        try {
            response.put("storage_account", STORAGE_ACCOUNT_NAME);
            response.put("container", CONTAINER_NAME);
            response.put("status", "DNS resolution and connectivity test");
            response.put("endpoint", "https://" + STORAGE_ACCOUNT_NAME + ".blob.core.windows.net");
            
            // Test network connectivity to storage endpoint
            String storageEndpoint = STORAGE_ACCOUNT_NAME + ".blob.core.windows.net";
            InetAddress address = InetAddress.getByName(storageEndpoint);
            response.put("resolved_ip", address.getHostAddress());
            response.put("private_endpoint", address.getHostAddress().startsWith("10."));
            
        } catch (Exception e) {
            response.put("error", e.getMessage());
        }
        
        return response;
    }
}
EOFJAVA

# Create application properties
mkdir -p src/main/resources
cat > src/main/resources/application.properties << EOF
server.port=8080
spring.application.name=azure-networking-demo
logging.level.com.azure.demo=INFO
logging.level.org.springframework=WARN
EOF

# Build the application
echo "Building Spring Boot application..."
mvn clean package -DskipTests -q

# Check if build was successful
if [ ! -f "target/azure-networking-demo-1.0.0.jar" ]; then
    echo "Build failed, attempting fallback build..."
    mvn clean package -DskipTests -q -DfinalName=demo-app
fi

if [ $? -ne 0 ]; then 
    echo "Maven build failed" >> /home/azureuser/build-log.txt
    exit 1
fi

# Find the actual JAR file
JAR_FILE=$(find target/ -name "*.jar" | grep -v original | head -1)
if [ -z "$JAR_FILE" ]; then
    echo "No JAR file found, build failed" >> /home/azureuser/build-log.txt
    exit 1
fi

echo "Found JAR file: $JAR_FILE"

# Create systemd service with correct JAR path
sudo tee /etc/systemd/system/demo-app.service << EOFSERVICE
[Unit]
Description=Azure Networking Demo Spring Boot Application
After=network.target

[Service]
Type=simple
User=azureuser
WorkingDirectory=/home/azureuser/spring-boot-app
ExecStart=/usr/bin/java -jar /home/azureuser/spring-boot-app/$JAR_FILE
Environment=STORAGE_ACCOUNT_NAME=${storage_account_name}
Environment=CONTAINER_NAME=${container_name}
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOFSERVICE

# Set proper ownership
chown -R azureuser:azureuser /home/azureuser/spring-boot-app

# Enable and start the service
sudo systemctl daemon-reload
sudo systemctl enable demo-app
sudo systemctl start demo-app

# Wait for application to start
for i in {1..30}; do
    if curl -s http://localhost:8080/health >/dev/null; then
        echo "Spring Boot application is up"
        break
    fi
    sleep 5
done

# Create test scripts
cat > /home/azureuser/test-app.sh << 'SCRIPT'
#!/bin/bash
echo "=== Spring Boot Application Status ==="
sudo systemctl status demo-app --no-pager -l
echo ""
echo "=== Application Health Check ==="
curl -s http://localhost:8080/health | python3 -m json.tool 2>/dev/null || echo "App not responding"
echo ""
echo "=== VM Info ==="
curl -s http://localhost:8080/api/vm-info | python3 -m json.tool 2>/dev/null || echo "VM endpoint not responding"
echo ""
echo "=== Network Test ==="
curl -s http://localhost:8080/api/network-test | python3 -m json.tool 2>/dev/null || echo "Network endpoint not responding"
echo ""
echo "=== Storage Test ==="
curl -s http://localhost:8080/api/storage-test | python3 -m json.tool 2>/dev/null || echo "Storage endpoint not responding"
SCRIPT

chmod +x /home/azureuser/test-app.sh
chown azureuser:azureuser /home/azureuser/test-app.sh

# Create cross-VNet test script
cat > /home/azureuser/test-cross-vnet.sh << 'SCRIPT'
#!/bin/bash
echo "=== Cross-VNet Connectivity Test ==="
echo "Testing connectivity to secondary VNet..."
echo ""
for ip in 10.1.2.{4..10}; do
    if ping -c 1 -W 2 $ip >/dev/null 2>&1; then
        echo "SUCCESS: Can reach secondary VM at $ip"
        echo "Testing web server..."
        curl -s http://$ip | head -n 5
        break
    fi
done
SCRIPT

chmod +x /home/azureuser/test-cross-vnet.sh
chown azureuser:azureuser /home/azureuser/test-cross-vnet.sh

# Log startup results
echo "Spring Boot application deployment completed" >> /home/azureuser/startup-log.txt
/home/azureuser/test-app.sh >> /home/azureuser/startup-log.txt 2>&1