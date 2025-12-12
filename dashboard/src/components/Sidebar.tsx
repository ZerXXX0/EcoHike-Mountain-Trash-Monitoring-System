/**
 * Sidebar Component
 * 
 * Navigation sidebar with links to main pages.
 */

import { NavLink } from 'react-router-dom';
import {
  LayoutDashboard,
  Camera,
  Map,
  Settings,
  Trash2,
} from 'lucide-react';

const navItems = [
  { path: '/', icon: LayoutDashboard, label: 'Dashboard' },
  { path: '/detections', icon: Camera, label: 'Detections' },
  { path: '/map', icon: Map, label: 'Map' },
  { path: '/settings', icon: Settings, label: 'Settings' },
];

export default function Sidebar() {
  return (
    <aside className="w-64 bg-dark-100 border-r border-gray-800 flex flex-col">
      {/* Logo */}
      <div className="h-16 flex items-center gap-3 px-6 border-b border-gray-800">
        <div className="w-10 h-10 bg-primary-500 rounded-lg flex items-center justify-center">
          <Trash2 className="w-6 h-6 text-white" />
        </div>
        <div>
          <h1 className="font-bold text-white">Trail Monitor</h1>
          <p className="text-xs text-gray-500">Trash Detection</p>
        </div>
      </div>

      {/* Navigation */}
      <nav className="flex-1 py-6">
        <ul className="space-y-1 px-3">
          {navItems.map((item) => (
            <li key={item.path}>
              <NavLink
                to={item.path}
                className={({ isActive }) =>
                  `flex items-center gap-3 px-4 py-3 rounded-lg transition-colors ${
                    isActive
                      ? 'bg-primary-500/10 text-primary-500'
                      : 'text-gray-400 hover:text-white hover:bg-dark-400'
                  }`
                }
              >
                <item.icon className="w-5 h-5" />
                <span>{item.label}</span>
              </NavLink>
            </li>
          ))}
        </ul>
      </nav>

      {/* Footer */}
      <div className="p-4 border-t border-gray-800">
        <p className="text-xs text-gray-500 text-center">
          v1.0.0 • Mountain Trash Monitor
        </p>
      </div>
    </aside>
  );
}
