import React, { useEffect, useState } from "react";
import axios from "axios";
import "./Tickets.css";

const Tickets = ({ env }) => {
  const [tasks, setTasks] = useState([]);
  // API base URLs come from build-time environment variables (frontend/.env).
  // In Docker they are relative paths ("/api/dev", "/api/prod") that the
  // frontend's nginx proxies to the backend containers, so the app works on
  // any server IP. The localhost fallbacks keep `npm start` working locally.
  const devApi = process.env.REACT_APP_DEV_API_URL || "http://localhost:3001";
  const prodApi = process.env.REACT_APP_PROD_API_URL || "http://localhost:3002";
  const apiUrl = `${env === "dev" ? devApi : prodApi}/api/tickets`;
  useEffect(() => {
    axios
      .get(apiUrl)
      .then((response) => setTasks(response.data.tasks))
      .catch((error) => console.error("Error fetching data:", error));
  }, [apiUrl]);

  return (
    <div className="tickets-container">
      <h1>{env.toUpperCase()} Tickets</h1>
      <div className="task-container">
        <div className="column completed">
          <h2>Completed Tickets</h2>
          <ul>
            {tasks.filter(task => task.completed).map((task, index) => (
              <li key={index} className="task-item">
                {task.title} ({task.description})
                <br />
                <span className="created-at">Created At: {task.created_at}</span>
              </li>
            ))}
          </ul>
        </div>
        <div className="column pending">
          <h2>Pending Tickets</h2>
          <ul>
            {tasks.filter(task => !task.completed).map((task, index) => (
              <li key={index} className="task-item">
                {task.title} ({task.description})
                <br />
                <span className="created-at">Created At: {task.created_at}</span>
              </li>
            ))}
          </ul>
        </div>
      </div>
    </div>
  );
};

export default Tickets;
