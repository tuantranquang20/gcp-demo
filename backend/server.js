const express = require('express');
const app = express();
const port = process.env.PORT || 8080;

app.use(express.json());

// CORS đơn giản - cho phép tất cả (vì dùng Load Balancer cùng domain)
app.use((req, res, next) => {
  res.header('Access-Control-Allow-Origin', '*');
  res.header('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  res.header('Access-Control-Allow-Headers', 'Content-Type');
  if (req.method === 'OPTIONS') return res.sendStatus(200);
  next();
});

let activeRequests = 0;
const MAX_REQUESTS = 80;

app.use((req, res, next) => {
  activeRequests++;
  console.log(`Active requests: ${activeRequests}`);
  
  if (activeRequests > MAX_REQUESTS) {
    activeRequests--;
    return res.status(503).json({ 
      error: 'Service overloaded',
      message: 'Too many requests'
    });
  }
  
  res.on('finish', () => { activeRequests--; });
  next();
});

app.get('/health', (req, res) => {
  res.status(200).json({ 
    status: 'healthy',
    activeRequests: activeRequests,
    timestamp: new Date().toISOString()
  });
});

app.get('/api/data', (req, res) => {
  setTimeout(() => {
    res.json({
      data: [
        { id: 1, name: 'Item 1', value: 100 },
        { id: 2, name: 'Item 2', value: 200 },
        { id: 3, name: 'Item 3', value: 300 }
      ],
      timestamp: new Date().toISOString()
    });
  }, 100);
});

app.post('/api/process', (req, res) => {
  const { input } = req.body;
  setTimeout(() => {
    res.json({
      result: `Processed: ${input}`,
      processingTime: '2s',
      timestamp: new Date().toISOString()
    });
  }, 2000);
});

app.get('/api/slow', (req, res) => {
  const delay = parseInt(req.query.delay) || 5000;
  setTimeout(() => {
    res.json({ 
      message: 'Slow response completed',
      delay: delay 
    });
  }, delay);
});

app.get('/api/status', (req, res) => {
  res.json({
    activeRequests: activeRequests,
    maxRequests: MAX_REQUESTS,
    utilizationPercent: Math.round((activeRequests / MAX_REQUESTS) * 100),
    instanceId: process.env.K_REVISION || 'local',
    timestamp: new Date().toISOString()
  });
});

app.get('/api/error503', (req, res) => {
  console.log('Simulating 503 error');
  res.status(503).json({
    error: 'Service Unavailable',
    message: 'Simulated overload for testing',
    timestamp: new Date().toISOString()
  });
});

// Endpoint trả random error (70% thành công, 30% lỗi)
app.get('/api/random-error', (req, res) => {
  const random = Math.random();
  
  if (random < 0.7) {
    // 70% success
    res.json({
      status: 'success',
      data: { message: 'Request successful' },
      timestamp: new Date().toISOString()
    });
  } else if (random < 0.85) {
    // 15% -> 503
    console.log('Random 503 error');
    res.status(503).json({
      error: 'Service Unavailable',
      message: 'Random 503 error',
      timestamp: new Date().toISOString()
    });
  } else {
    // 15% -> 500
    console.log('Random 500 error');
    res.status(500).json({
      error: 'Internal Server Error',
      message: 'Random 500 error',
      timestamp: new Date().toISOString()
    });
  }
});


// Endpoint test các loỗi khác
app.get('/api/error/:code', (req, res) => {
  const errorCode = parseInt(req.params.code);
  console.log(`Simulating ${errorCode} error`);
  
  const errorMessages = {
    500: 'Internal Server Error',
    501: 'Not Implemented',
    502: 'Bad Gateway',
    503: 'Service Unavailable',
    504: 'Gateway Timeout'
  };
  
  res.status(errorCode).json({
    error: errorMessages[errorCode] || 'Server Error',
    message: `Simulated ${errorCode} error for testing`,
    timestamp: new Date().toISOString()
  });
});

app.listen(port, '0.0.0.0', () => {
  console.log(`Backend server running on port ${port}`);
});
