// ĐƠN GIẢN: Cùng domain với Load Balancer
const BACKEND_URL = window.location.origin;

let statusInterval;
let testRunning = false;
let testStats = {
    total: 0,
    success: 0,
    error: 0,
    responseTimes: []
};

document.addEventListener('DOMContentLoaded', () => {
    startStatusMonitoring();
    setupEventListeners();
    addLog('System initialized', 'info');
});

function setupEventListeners() {
    document.getElementById('start-test-btn').addEventListener('click', startLoadTest);
    document.getElementById('stop-test-btn').addEventListener('click', stopLoadTest);
}

function startStatusMonitoring() {
    updateStatus();
    statusInterval = setInterval(updateStatus, 2000);
}

async function updateStatus() {
    try {
        const response = await fetch(`${BACKEND_URL}/api/status`);
        const data = await response.json();
        
        document.getElementById('active-requests').textContent = data.activeRequests;
        document.getElementById('utilization').textContent = `${data.utilizationPercent}%`;
        document.getElementById('instance-id').textContent = data.instanceId;
        document.getElementById('last-update').textContent = new Date(data.timestamp).toLocaleTimeString();
        
        const progressFill = document.getElementById('progress-fill');
        progressFill.style.width = `${data.utilizationPercent}%`;
        
        if (data.utilizationPercent > 80) {
            progressFill.style.background = 'linear-gradient(90deg, #e74c3c 0%, #c0392b 100%)';
        } else if (data.utilizationPercent > 50) {
            progressFill.style.background = 'linear-gradient(90deg, #f39c12 0%, #e67e22 100%)';
        } else {
            progressFill.style.background = 'linear-gradient(90deg, #667eea 0%, #764ba2 100%)';
        }
    } catch (error) {
        addLog(`Status check failed: ${error.message}`, 'error');
    }
}

async function startLoadTest() {
    const requestCount = parseInt(document.getElementById('request-count').value);
    const concurrent = parseInt(document.getElementById('concurrent-count').value);
    
    testRunning = true;
    testStats = { total: 0, success: 0, error: 0, responseTimes: [] };
    
    document.getElementById('start-test-btn').disabled = true;
    document.getElementById('stop-test-btn').disabled = false;
    
    addLog(`Starting load test: ${requestCount} requests, ${concurrent} concurrent`, 'info');
    
    for (let i = 0; i < requestCount && testRunning; i += concurrent) {
        const batch = Math.min(concurrent, requestCount - i);
        const promises = [];
        
        for (let j = 0; j < batch; j++) {
            promises.push(sendTestRequest());
        }
        
        await Promise.allSettled(promises);
        updateTestResults();
        await new Promise(resolve => setTimeout(resolve, 100));
    }
    
    stopLoadTest();
}

function stopLoadTest() {
    testRunning = false;
    document.getElementById('start-test-btn').disabled = false;
    document.getElementById('stop-test-btn').disabled = true;
    addLog('Load test stopped', 'info');
}

async function sendTestRequest() {
    const startTime = Date.now();
    testStats.total++;
    
    try {
        const response = await fetch(`${BACKEND_URL}/api/data`);
        const responseTime = Date.now() - startTime;
        
        if (response.ok) {
            testStats.success++;
            testStats.responseTimes.push(responseTime);
        } else if (response.status === 503) {
            testStats.error++;
            addLog(`Request failed with 503 - System overloaded`, 'error');
        } else {
            testStats.error++;
        }
    } catch (error) {
        testStats.error++;
        testStats.responseTimes.push(Date.now() - startTime);
    }
}

function updateTestResults() {
    document.getElementById('total-requests').textContent = testStats.total;
    document.getElementById('success-count').textContent = testStats.success;
    document.getElementById('error-count').textContent = testStats.error;
    
    const avgTime = testStats.responseTimes.length > 0
        ? Math.round(testStats.responseTimes.reduce((a, b) => a + b, 0) / testStats.responseTimes.length)
        : 0;
    document.getElementById('avg-response').textContent = `${avgTime}ms`;
}

async function testGetData() {
    addLog('Testing GET /api/data...', 'info');
    try {
        const response = await fetch(`${BACKEND_URL}/api/data`);
        const data = await response.json();
        displayApiResponse(data);
        addLog('GET /api/data successful', 'success');
    } catch (error) {
        displayApiResponse({ error: error.message });
        addLog(`GET /api/data failed: ${error.message}`, 'error');
    }
}

async function testProcess() {
    addLog('Testing POST /api/process...', 'info');
    try {
        const response = await fetch(`${BACKEND_URL}/api/process`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ input: 'Test data' })
        });
        const data = await response.json();
        displayApiResponse(data);
        addLog('POST /api/process successful', 'success');
    } catch (error) {
        displayApiResponse({ error: error.message });
        addLog(`POST /api/process failed: ${error.message}`, 'error');
    }
}

async function testSlowEndpoint() {
    addLog('Testing GET /api/slow (5s delay)...', 'info');
    try {
        const response = await fetch(`${BACKEND_URL}/api/slow?delay=5000`);
        const data = await response.json();
        displayApiResponse(data);
        addLog('GET /api/slow successful', 'success');
    } catch (error) {
        displayApiResponse({ error: error.message });
        addLog(`GET /api/slow failed: ${error.message}`, 'error');
    }
}

// Thêm các function test error vào cuối file

async function testError503() {
    addLog('Testing GET /api/error503...', 'info');
    try {
        const response = await fetch(`${BACKEND_URL}/api/error503`);
        const data = await response.json();
        displayApiResponse({ 
            status: response.status,
            statusText: response.statusText,
            ...data 
        });
        addLog(`GET /api/error503 returned ${response.status}`, 'error');
    } catch (error) {
        displayApiResponse({ error: error.message });
        addLog(`GET /api/error503 failed: ${error.message}`, 'error');
    }
}

async function testErrorRandom() {
    addLog('Testing GET /api/random-error...', 'info');
    try {
        const response = await fetch(`${BACKEND_URL}/api/random-error`);
        const data = await response.json();
        displayApiResponse({ 
            status: response.status,
            statusText: response.statusText,
            ...data 
        });
        addLog(`GET /api/random-error returned ${response.status}`, 'error');
    } catch (error) {
        displayApiResponse({ error: error.message });
        addLog(`GET /api/random-error failed: ${error.message}`, 'error');
    }
}

function displayApiResponse(data) {
    document.getElementById('response-display').textContent = JSON.stringify(data, null, 2);
}

function addLog(message, type = 'info') {
    const logsDiv = document.getElementById('logs');
    const timestamp = new Date().toLocaleTimeString();
    const logEntry = document.createElement('div');
    logEntry.className = `log-entry log-${type}`;
    logEntry.textContent = `[${timestamp}] ${message}`;
    logsDiv.insertBefore(logEntry, logsDiv.firstChild);
    
    while (logsDiv.children.length > 100) {
        logsDiv.removeChild(logsDiv.lastChild);
    }
}
