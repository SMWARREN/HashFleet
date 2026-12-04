import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import UserGuide from './components/UserGuide'
import './styles.css'
import './user-guide.css'

createRoot(document.getElementById('root')!).render(<StrictMode><UserGuide /></StrictMode>)
