/**
 * Settings Page
 * 
 * Application configuration.
 */

import { useState, useEffect } from 'react';
import { Save, RefreshCw, Server, Database, Shield } from 'lucide-react';
import api from '../services/api';

export default function Settings() {
  const [apiUrl, setApiUrl] = useState(import.meta.env.VITE_API_URL || 'http://localhost:8000');
  const [connectionStatus, setConnectionStatus] = useState<'checking' | 'connected' | 'error'>('checking');
  const [serverInfo, setServerInfo] = useState<{ version: string } | null>(null);

  useEffect(() => {
    checkConnection();
  }, []);

  const checkConnection = async () => {
    setConnectionStatus('checking');
    try {
      const health = await api.healthCheck();
      setServerInfo({ version: health.version });
      setConnectionStatus('connected');
    } catch {
      setConnectionStatus('error');
    }
  };

  return (
    <div className="max-w-3xl mx-auto space-y-6">
      {/* Header */}
      <div>
        <h1 className="text-2xl font-bold text-white">Settings</h1>
        <p className="text-gray-400">Configure dashboard settings</p>
      </div>

      {/* Connection status */}
      <div className="bg-dark-400 rounded-xl p-6">
        <div className="flex items-center gap-3 mb-4">
          <Server className="w-5 h-5 text-primary-500" />
          <h2 className="text-lg font-semibold text-white">Server Connection</h2>
        </div>

        <div className="space-y-4">
          <div>
            <label className="block text-sm text-gray-400 mb-2">API URL</label>
            <div className="flex gap-2">
              <input
                type="text"
                value={apiUrl}
                onChange={(e) => setApiUrl(e.target.value)}
                className="flex-1 px-4 py-2 bg-dark-300 border border-gray-700 rounded-lg text-white"
                placeholder="http://localhost:8000"
              />
              <button
                onClick={checkConnection}
                className="px-4 py-2 bg-dark-300 text-gray-400 hover:text-white rounded-lg transition-colors"
              >
                <RefreshCw className={`w-5 h-5 ${connectionStatus === 'checking' ? 'animate-spin' : ''}`} />
              </button>
            </div>
          </div>

          <div className="flex items-center gap-3 p-4 rounded-lg bg-dark-300">
            <div
              className={`w-3 h-3 rounded-full ${
                connectionStatus === 'connected'
                  ? 'bg-green-500'
                  : connectionStatus === 'error'
                  ? 'bg-red-500'
                  : 'bg-yellow-500 animate-pulse'
              }`}
            />
            <span className="text-gray-300">
              {connectionStatus === 'connected' && `Connected to server v${serverInfo?.version}`}
              {connectionStatus === 'error' && 'Connection failed'}
              {connectionStatus === 'checking' && 'Checking connection...'}
            </span>
          </div>
        </div>
      </div>

      {/* Database info */}
      <div className="bg-dark-400 rounded-xl p-6">
        <div className="flex items-center gap-3 mb-4">
          <Database className="w-5 h-5 text-primary-500" />
          <h2 className="text-lg font-semibold text-white">Database</h2>
        </div>

        <div className="grid grid-cols-2 gap-4">
          <div className="p-4 rounded-lg bg-dark-300">
            <p className="text-sm text-gray-400">Type</p>
            <p className="text-white font-medium">PostgreSQL / SQLite</p>
          </div>
          <div className="p-4 rounded-lg bg-dark-300">
            <p className="text-sm text-gray-400">Status</p>
            <p className="text-green-500 font-medium">Connected</p>
          </div>
        </div>
      </div>

      {/* Security */}
      <div className="bg-dark-400 rounded-xl p-6">
        <div className="flex items-center gap-3 mb-4">
          <Shield className="w-5 h-5 text-primary-500" />
          <h2 className="text-lg font-semibold text-white">Security</h2>
        </div>

        <div className="space-y-4">
          <div>
            <label className="block text-sm text-gray-400 mb-2">API Key</label>
            <input
              type="password"
              placeholder="Enter API key for mobile sync"
              className="w-full px-4 py-2 bg-dark-300 border border-gray-700 rounded-lg text-white"
            />
            <p className="text-xs text-gray-500 mt-1">
              Set this on the server via API_KEY environment variable
            </p>
          </div>
        </div>
      </div>

      {/* About */}
      <div className="bg-dark-400 rounded-xl p-6">
        <h2 className="text-lg font-semibold text-white mb-4">About</h2>
        <div className="space-y-2 text-sm">
          <div className="flex justify-between">
            <span className="text-gray-400">Dashboard Version</span>
            <span className="text-white">1.0.0</span>
          </div>
          <div className="flex justify-between">
            <span className="text-gray-400">Backend Version</span>
            <span className="text-white">{serverInfo?.version || 'N/A'}</span>
          </div>
          <div className="flex justify-between">
            <span className="text-gray-400">Project</span>
            <span className="text-white">Mountain Trash Monitor</span>
          </div>
        </div>
      </div>

      {/* Save button */}
      <div className="flex justify-end">
        <button className="flex items-center gap-2 px-6 py-3 bg-primary-500 text-white rounded-lg hover:bg-primary-600 transition-colors">
          <Save className="w-5 h-5" />
          <span>Save Settings</span>
        </button>
      </div>
    </div>
  );
}
